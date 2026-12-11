#include <atomic>
#ifdef _CUDA_ENABLED
#include "src/acc/cuda/cuda_kernels/diff2_coarse_tiled.cuh"
#include "src/acc/cuda/cuda_sigfinal.cuh"
#include "src/acc/cuda/h7s10.cuh"
#include "src/acc/cuda/h14_cache.h"
#include "src/acc/cuda/h14_wdiff.cuh"
#include "src/acc/cuda/i72_obody.cuh"
#include "src/acc/cuda/i93_act.cuh"
#endif
#include "src/acc/acc_stage_timer.h"
#include "src/acc/acc_ctf_cache_job.h"
#include "src/acc/acc_ctf_cache_key.h"
static omp_lock_t global_mutex;

#ifdef _SYCL_ENABLED
#include "src/acc/sycl/sycl_virtual_dev.h"
using deviceStream_t = virtualSYCL*;
#endif

// I56: stream for AccPtrs that the image-preparation stage creates with an explicit stream argument (upstream passes 0,
// i.e. the per-thread default stream). With RELION_PREP_PRIORITY=1 they must live on the prep stream like every other
// op of the stage; otherwise their init/reductions race with the stage's kernels on the prep stream.
#ifdef _CUDA_ENABLED
#define I56_PREP_STREAM(mlo) (((mlo)->prepStream == cudaStreamPerThread) ? (cudaStream_t)0 : (mlo)->prepStream)
#else
#define I56_PREP_STREAM(mlo) 0
#endif
// ----------------------------------------------------------------------------
// -------------------- getFourierTransformsAndCtfs ---------------------------
// ----------------------------------------------------------------------------

// I72-H1: host producer of the multi-body masked subtraction (inverse FFT -> soft mask -> forward FFT of the summed
// other-body projections). The stock code transforms into the particle's own image array, so the worker's FFTW plans
// are rebuilt for every particle and body, and softMaskOutsideMap evaluates sqrt and cos for every pixel twice.
// Here each worker keeps one real scratch array (plans are reused) and, per mask radius (it depends on the target
// body), a table of the pixels at or beyond the radius with their raised-cosine weights, computed once with the stock
// expressions; the background sum and the
// masking visit those pixels in the stock order with the stock arithmetic. RELION_I72_HOSTSUB: unset/1 = on,
// 0 = stock, 2 = run both and abort unless the masked other-body sum is bitwise identical.
static inline int i72HostSubMode()
{
	static const int m = [] { const char *e = getenv("RELION_I72_HOSTSUB"); return (e != NULL && *e) ? atoi(e) : 1; }();
	return m;
}

struct I72MaskTable
{
	long int xdim = -1, ydim = -1, zdim = -1, x0 = 0, y0 = 0, z0 = 0;
	RFLOAT radius = 0., width = 0.;
	std::vector<long int> idx;      // linear index of each pixel with r >= radius, in FOR_ALL_ELEMENTS_IN_ARRAY3D order
	std::vector<RFLOAT> rc;         // raised cosine (edge pixels)
	std::vector<char> outside;      // 1: r > radius + width (background value), 0: edge pixel
};

// softMaskOutsideMap(vol, radius, cosine_width) (src/mask.cpp, Mnoise == NULL) with the per-pixel geometry cached
static inline void i72SoftMaskOutsideMap(MultidimArray<RFLOAT> &vol, RFLOAT radius, RFLOAT cosine_width)
{
	vol.setXmippOrigin();
	if (radius < 0)
		radius = (RFLOAT)XSIZE(vol)/2.;
	// One table per (shape, origin, radius, width): the multi-body radius depends on the target body
	// (max_radius_mask_bodies[ibody] + offset range), and a worker alternates bodies from call to call.
	thread_local std::vector<I72MaskTable> cache;
	thread_local size_t next_slot = 0;
	I72MaskTable *tp = NULL;
	for (I72MaskTable &c : cache)
		if (c.xdim == XSIZE(vol) && c.ydim == YSIZE(vol) && c.zdim == ZSIZE(vol) && c.x0 == STARTINGX(vol) &&
		    c.y0 == STARTINGY(vol) && c.z0 == STARTINGZ(vol) && c.radius == radius && c.width == cosine_width)
		{
			tp = &c;
			break;
		}
	if (tp == NULL)
	{
		if (cache.size() < 16)
		{
			cache.emplace_back();
			tp = &cache.back();
		}
		else
		{
			tp = &cache[next_slot];
			next_slot = (next_slot + 1) % cache.size();
		}
		I72MaskTable &t = *tp;
		t.xdim = XSIZE(vol); t.ydim = YSIZE(vol); t.zdim = ZSIZE(vol);
		t.x0 = STARTINGX(vol); t.y0 = STARTINGY(vol); t.z0 = STARTINGZ(vol);
		t.radius = radius; t.width = cosine_width;
		t.idx.clear(); t.rc.clear(); t.outside.clear();
		RFLOAT r, radius_p, raisedcos;
		radius_p = radius + cosine_width;
		FOR_ALL_ELEMENTS_IN_ARRAY3D(vol)
		{
			r = sqrt((RFLOAT)(k*k + i*i + j*j));
			if (r < radius)
				continue;
			const long int n = (k - STARTINGZ(vol)) * YXSIZE(vol) + (i - STARTINGY(vol)) * XSIZE(vol) + (j - STARTINGX(vol));
			if (r > radius_p)
			{
				t.idx.push_back(n); t.rc.push_back(0.); t.outside.push_back(1);
			}
			else
			{
				raisedcos = 0.5 + 0.5 * cos(PI * (radius_p - r) / cosine_width );
				t.idx.push_back(n); t.rc.push_back(raisedcos); t.outside.push_back(0);
			}
		}
	}
	const I72MaskTable &t = *tp;
	RFLOAT *d = MULTIDIM_ARRAY(vol);
	RFLOAT sum_bg = 0., sum = 0.;
	const size_t nt = t.idx.size();
	for (size_t q = 0; q < nt; q++)
	{
		if (t.outside[q])
		{
			sum    += 1.;
			sum_bg += d[t.idx[q]];
		}
		else
		{
			sum += t.rc[q];
			sum_bg += t.rc[q] * d[t.idx[q]];
		}
	}
	sum_bg /= sum;
	for (size_t q = 0; q < nt; q++)
	{
		if (t.outside[q])
			d[t.idx[q]] = sum_bg;
		else
			d[t.idx[q]] = (1 - t.rc[q]) * d[t.idx[q]] + t.rc[q] * sum_bg;
	}
}

#ifdef _CUDA_ENABLED
// H7-S10 (src/acc/cuda/h7s10.cuh): particles whose host transforms are exactly the device transforms (no host-side
// beam-tilt/MTF/multibody/subtomogram changes) and whose passes use the standard (non-CC) arithmetic.
template <class MlClass>
static inline bool h7s10Eligible(MlOptimiser *baseMLO, MlClass *accMLO, OptimisationParamters &op, SamplingParameters &sp)
{
	if (!h7s10::enabled() || sizeof(XFLOAT) != sizeof(float) || sizeof(RFLOAT) != sizeof(double))
		return false;
	return !accMLO->dataIs3D && sp.nr_images == 1 && !op.is_tomo && baseMLO->mymodel.nr_bodies == 1 &&
		!baseMLO->do_helical_refine && !((baseMLO->iter == 1 && baseMLO->do_firstiter_cc) || baseMLO->do_always_cc) &&
		!baseMLO->mydata.obsModel.hasOddZernike && !baseMLO->mydata.obsModel.hasMultipleMtfs &&
		!(baseMLO->has_converged && baseMLO->do_use_reconstruct_images) && baseMLO->do_map;
}

// Device float Minvsigma2 for (optics group, size, kind), taken from op.local_Minvsigma2 (the host array of the
// current pass; kind 1 = weighted sums, after storeWeightedSums has set its DC term) on the first request of this
// E-step. NULL when the host array does not have that size.
// f: AccPtrFactory or AccPtr (anything with make<T>(size): allocator and stream of the consumer)
template <class MlClass, class F>
static inline XFLOAT *h7s10Minv(MlClass *accMLO, OptimisationParamters &op, int group, size_t n, int kind, F &f)
{
	if (!accMLO->s10minv)
		accMLO->s10minv = std::shared_ptr<void>(new h7s10::MinvCache(), [](void *p) { delete (h7s10::MinvCache *) p; });
	h7s10::MinvCache *c = (h7s10::MinvCache *) accMLO->s10minv.get();
	XFLOAT *d = c->find(group, n, kind);
	if (d != NULL)
		return d;
	if ((size_t) op.local_Minvsigma2.nzyxdim != n)
		return NULL;
	h7s10::MinvCache::Entry e;
	e.group = group;
	e.size = n;
	e.kind = kind;
	e.d.reset(new AccPtr<XFLOAT>(f.template make<XFLOAT>(n)));
	e.d->allAlloc();
	for (size_t i = 0; i < n; i++)
		(*e.d)[i] = *(op.local_Minvsigma2.data + i);
	e.d->cpToDevice();
	c->e.push_back(std::move(e));
	return ~(*c->e.back().d);
}

// Fill op.Fimg / op.Fimg_nomask from the device transforms when they were not downloaded (mode 1) and a host consumer
// needs them (same float -> double conversion as normalizeAndTransformImage).
static inline void h7s10EnsureHost(OptimisationParamters &op)
{
	h7s10::ParticleData *pd = h7s10::get(op.s10);
	if (pd == NULL || pd->hostValid)
		return;
	AccPtr<ACCCOMPLEX> *src[2] = { pd->fimg.get(), pd->fimgNomask.get() };
	MultidimArray<Complex > *dst[2] = { &op.Fimg.at(0), &op.Fimg_nomask.at(0) };
	for (int k = 0; k < 2; k++)
	{
		src[k]->cpToHost();
		src[k]->streamSync();
		MultidimArray<Complex > &o = *dst[k];
		for (unsigned long i = 0; i < o.nzyxdim; i++)
		{
			o.data[i].real = (RFLOAT) (*src[k])[i].x;
			o.data[i].imag = (RFLOAT) (*src[k])[i].y;
		}
	}
	pd->hostValid = true;
}

// Coarse/fine pass: Minvsigma2 for a device-built Fimg_/corr_img, or NULL when the particle has no device data or the
// sizes do not match (the caller then builds and uploads the host arrays).
template <class MlClass, class F>
static inline XFLOAT *h7s10PassMinv(MlClass *accMLO, OptimisationParamters &op, F &f, size_t image_size,
		int pass_size, int optics_group)
{
	h7s10::ParticleData *pd = h7s10::get(op.s10);
	if (pd == NULL || !pd->ready())
		return NULL;
	const int np = pass_size, nph = pass_size / 2 + 1;
	if ((size_t) np * nph != image_size || np > pd->cy || nph > pd->cx)
		return NULL;
	return h7s10Minv(accMLO, op, optics_group, image_size, 0, f);
}

// Coarse/fine pass: build Fimg_ (re, im) and corr_img on the device (mode 2: compare with the host-built arrays).
template <class MlClass>
static inline void h7s10PassLaunch(MlOptimiser *baseMLO, MlClass *accMLO, OptimisationParamters &op, XFLOAT *minv,
		AccPtr<XFLOAT> &Fimg_, AccPtr<XFLOAT> &corr_img, size_t image_size, int pass_size, long int group_id,
		XFLOAT scale_correction)
{
	h7s10::ParticleData *pd = h7s10::get(op.s10);
	const int np = pass_size, nph = pass_size / 2 + 1;
	const bool identity = (np == pd->cy && nph == pd->cx);
	const XFLOAT myscale = baseMLO->mymodel.scale_correction[group_id];
	const int nb = (int) ((image_size + 255) / 256);
	h7s10::cuda_kernel_s10_pass<<<nb, 256, 0, Fimg_.getStream()>>>(
			(const float2 *) ~(*pd->fimg), ~(*pd->fctf), minv,
			~Fimg_, (~Fimg_) + image_size, ~corr_img,
			np, nph, pd->cy, pd->cx, identity ? 1 : 0,
			scale_correction, baseMLO->do_ctf_correction ? 1 : 0, baseMLO->refs_are_ctf_corrected ? 1 : 0,
			baseMLO->do_scale_correction ? 1 : 0, myscale);
	LAUNCH_PRIVATE_ERROR(cudaGetLastError(), accMLO->errorStatus);
	if (h7s10::checking())
	{
		h7s10::checkEqual(~Fimg_, Fimg_.getHostPtr(), 2 * image_size, Fimg_.getStream(), "pass Fimg_", (long) op.part_id);
		h7s10::checkEqual(~corr_img, corr_img.getHostPtr(), image_size, corr_img.getStream(), "pass corr_img", (long) op.part_id);
	}
}

// H14-S1: AccUtilities::TranslateAndNormCorrect (utilities_impl.h) with the input floats taken from the device image
// cache (src != NULL) instead of converting and uploading img_in; on a first use the uploaded floats are also copied
// into the cache slot (fill != NULL) before the in-place norm correction. Same kernels, same launch shapes.
// RELION_H14_IMGCACHE=2: on a hit, upload as before and abort unless the slot holds exactly the uploaded floats.
static void h14TranslateAndNormCorrect(MultidimArray<RFLOAT > &img_in, const XFLOAT *src, XFLOAT *fill,
		AccPtr<XFLOAT> &img_out, XFLOAT normcorr, RFLOAT xOff, RFLOAT yOff, RFLOAT zOff, bool DATA3D, long part_id)
{
	AccPtr<XFLOAT> temp = img_out.make<XFLOAT>(img_in.nzyxdim);
	const size_t bytes = (size_t) img_in.nzyxdim * sizeof(XFLOAT);
	if (src != NULL && h14::imgCacheMode() != 2)
	{
		temp.accAlloc();
		HANDLE_ERROR(cudaMemcpyAsync(~temp, src, bytes, cudaMemcpyDeviceToDevice, temp.getStream()));
	}
	else
	{
		temp.allAlloc();
		for (unsigned long i = 0; i < img_in.nzyxdim; i++)
			temp[i] = (XFLOAT) img_in.data[i];
		temp.cpToDevice();
		if (src != NULL)
		{
			std::vector<XFLOAT> h(img_in.nzyxdim);
			HANDLE_ERROR(cudaMemcpyAsync(h.data(), src, bytes, cudaMemcpyDeviceToHost, temp.getStream()));
			HANDLE_ERROR(cudaStreamSynchronize(temp.getStream()));
			for (unsigned long i = 0; i < img_in.nzyxdim; i++)
				if (memcmp(&h[i], &temp[i], sizeof(XFLOAT)) != 0)
				{
					fprintf(stderr, "H14_IMGCACHE_CHECK MISMATCH part %ld element %lu cached %.9g uploaded %.9g\n", part_id, i, (double) h[i], (double) temp[i]);
					abort();
				}
			static std::atomic<long> nok(0);
			const long k = ++nok;
			if ((k & (k - 1)) == 0)
				fprintf(stderr, "H14_IMGCACHE_CHECK ok %ld\n", k);
		}
		if (fill != NULL)
			HANDLE_ERROR(cudaMemcpyAsync(fill, ~temp, bytes, cudaMemcpyDeviceToDevice, temp.getStream()));
	}
	if (normcorr != 1)
	{
		int BSZ = ( (int) ceilf(( float)temp.getSize() /(float)BLOCK_SIZE));
		CudaKernels::cuda_kernel_multi<XFLOAT><<<BSZ,BLOCK_SIZE,0,temp.getStream()>>>(temp(),normcorr,temp.getSize());
	}
	if(temp.getAccPtr()==img_out.getAccPtr())
		CRITICAL(ERRUNSAFEOBJECTREUSE);
	int BSZ = ( (int) ceilf(( float)temp.getSize() /(float)BLOCK_SIZE));
	if (DATA3D)
		CudaKernels::cuda_kernel_translate3D<XFLOAT><<<BSZ,BLOCK_SIZE,0,temp.getStream()>>>(temp(),img_out(),img_in.zyxdim,img_in.xdim,img_in.ydim,img_in.zdim,xOff,yOff,zOff);
	else
		CudaKernels::cuda_kernel_translate2D<XFLOAT><<<BSZ,BLOCK_SIZE,0,temp.getStream()>>>(temp(),img_out(),img_in.zyxdim,img_in.xdim,img_in.ydim,xOff,yOff);
}
#endif

template <class MlClass>
void getFourierTransformsAndCtfs(long int part_id,
		OptimisationParamters &op,
		SamplingParameters &sp,
		MlOptimiser *baseMLO,
		MlClass *accMLO,
		AccPtrFactory ptrFactory,
		int ibody = 0
		)
{
		GTIC(accMLO->timer,"getFourierTransformsAndCtfs");
#ifdef TIMING
	if (part_id == baseMLO->exp_my_first_part_id)
		baseMLO->timer.tic(baseMLO->TIMING_ESP_FT);
#endif

	CUSTOM_ALLOCATOR_REGION_NAME("GFTCTF");
    Matrix2D<RFLOAT> Aori;
    int shiftdim = (accMLO->shiftsIs3D) ? 3 : 2 ;
    Matrix1D<RFLOAT> my_projected_com(shiftdim), my_refined_ibody_offset(shiftdim);

    // Get the norm_correction
    RFLOAT normcorr = DIRECT_A2D_ELEM(baseMLO->exp_metadata, op.metadata_offset, METADATA_NORM);

    // Safeguard against gold-standard separation
    if (baseMLO->do_split_random_halves)
    {
        int halfset = DIRECT_A2D_ELEM(baseMLO->exp_metadata, op.metadata_offset, METADATA_NR_SIGN);
        if (halfset != baseMLO->my_halfset)
        {
            std::cerr << "BUG!!! halfset= " << halfset << " my_halfset= " << baseMLO->my_halfset << " part_id= " << part_id << std::endl;
            REPORT_ERROR("BUG! Mixing gold-standard separation!!!!");
        }

    }

    // Get the optimal origin offsets from the previous iteration
    // Sjors 5mar18: it is very important that my_old_offset has baseMLO->mymodel.data_dim and not just (3), as transformCartesianAndHelicalCoords will give different results!!!
    Matrix1D<RFLOAT> my_old_offset(shiftdim), my_prior(shiftdim), my_old_offset_ori;
    int icol_rot, icol_tilt, icol_psi, icol_xoff, icol_yoff, icol_zoff;
    XX(my_old_offset) = DIRECT_A2D_ELEM(baseMLO->exp_metadata, op.metadata_offset, METADATA_XOFF);
    YY(my_old_offset) = DIRECT_A2D_ELEM(baseMLO->exp_metadata, op.metadata_offset, METADATA_YOFF);
    XX(my_prior)      = DIRECT_A2D_ELEM(baseMLO->exp_metadata, op.metadata_offset, METADATA_XOFF_PRIOR);
    YY(my_prior)      = DIRECT_A2D_ELEM(baseMLO->exp_metadata, op.metadata_offset, METADATA_YOFF_PRIOR);
    // Uninitialised priors were set to 999.
    if (XX(my_prior) > 998.99 && XX(my_prior) < 999.01)
        XX(my_prior) = 0.;
    if (YY(my_prior) > 998.99 && YY(my_prior) < 999.01)
        YY(my_prior) = 0.;

    if (accMLO->shiftsIs3D)
    {
        ZZ(my_old_offset) = DIRECT_A2D_ELEM(baseMLO->exp_metadata, op.metadata_offset, METADATA_ZOFF);
        ZZ(my_prior)      = DIRECT_A2D_ELEM(baseMLO->exp_metadata, op.metadata_offset, METADATA_ZOFF_PRIOR);
        // Unitialised priors were set to 999.
        if (ZZ(my_prior) > 998.99 && ZZ(my_prior) < 999.01)
            ZZ(my_prior) = 0.;
    }

    if (baseMLO->mymodel.nr_bodies > 1)
    {

        // 17May2017: Shift image to the projected COM for this body!
        // Aori is the original transformation matrix of the consensus refinement
        Euler_angles2matrix(DIRECT_A2D_ELEM(baseMLO->exp_metadata, op.metadata_offset, METADATA_ROT),
                            DIRECT_A2D_ELEM(baseMLO->exp_metadata, op.metadata_offset, METADATA_TILT),
                            DIRECT_A2D_ELEM(baseMLO->exp_metadata, op.metadata_offset, METADATA_PSI), Aori, false);
        my_projected_com = Aori * baseMLO->mymodel.com_bodies[ibody];
        // This will have made my_projected_com of size 3 again! resize to shiftdim
        int shiftdim = (accMLO->shiftsIs3D) ? 3 : 2 ;
        my_projected_com.resize(shiftdim);

        // Subtract the projected COM offset, to position this body in the center
        // Also keep the my_old_offset in my_old_offset_ori
        my_old_offset_ori = my_old_offset;
        my_old_offset -= my_projected_com;

        // Also get refined offset for this body
        icol_xoff = 3 + METADATA_LINE_LENGTH_BEFORE_BODIES + (ibody) * METADATA_NR_BODY_PARAMS;
        icol_yoff = 4 + METADATA_LINE_LENGTH_BEFORE_BODIES + (ibody) * METADATA_NR_BODY_PARAMS;
        icol_zoff = 5 + METADATA_LINE_LENGTH_BEFORE_BODIES + (ibody) * METADATA_NR_BODY_PARAMS;
        XX(my_refined_ibody_offset) = DIRECT_A2D_ELEM(baseMLO->exp_metadata, op.metadata_offset, icol_xoff);
        YY(my_refined_ibody_offset) = DIRECT_A2D_ELEM(baseMLO->exp_metadata, op.metadata_offset, icol_yoff);
        if (accMLO->shiftsIs3D)
            ZZ(my_refined_ibody_offset) = DIRECT_A2D_ELEM(baseMLO->exp_metadata, op.metadata_offset, icol_zoff);

        // For multi-body refinement: set the priors of the translations to zero (i.e. everything centred around consensus offset)
        my_prior.initZeros();
    }

    // Store priors on translations
    op.prior = my_prior;

    CTOC(accMLO->timer,"init");

    acc_stage_timer::Scope *_fts = new acc_stage_timer::Scope(acc_stage_timer::FT_PRIOR);
    CTIC(accMLO->timer,"nonZeroProb");
    // Orientational priors
    if (baseMLO->mymodel.nr_bodies > 1 )
    {

        // Centre local searches around the orientation from the previous iteration, this one goes with overall sigma2_ang
        // On top of that, apply prior on the deviation from (0,0,0) with mymodel.sigma_tilt_bodies[ibody] and mymodel.sigma_psi_bodies[ibody]
        icol_rot  = 0 + METADATA_LINE_LENGTH_BEFORE_BODIES + (ibody) * METADATA_NR_BODY_PARAMS;
        icol_tilt = 1 + METADATA_LINE_LENGTH_BEFORE_BODIES + (ibody) * METADATA_NR_BODY_PARAMS;
        icol_psi  = 2 + METADATA_LINE_LENGTH_BEFORE_BODIES + (ibody) * METADATA_NR_BODY_PARAMS;
        RFLOAT prior_rot  = DIRECT_A2D_ELEM(baseMLO->exp_metadata, op.metadata_offset, icol_rot);
        RFLOAT prior_tilt = DIRECT_A2D_ELEM(baseMLO->exp_metadata, op.metadata_offset, icol_tilt);
        RFLOAT prior_psi =  DIRECT_A2D_ELEM(baseMLO->exp_metadata, op.metadata_offset, icol_psi);
        baseMLO->sampling.selectOrientationsWithNonZeroPriorProbability(
                prior_rot, prior_tilt, prior_psi,
                sqrt(baseMLO->mymodel.sigma2_rot),
                sqrt(baseMLO->mymodel.sigma2_tilt),
                sqrt(baseMLO->mymodel.sigma2_psi),
                op.pointer_dir_nonzeroprior, op.directions_prior,
                op.pointer_psi_nonzeroprior, op.psi_prior, false, 3.,
                baseMLO->mymodel.sigma_tilt_bodies[ibody],
                baseMLO->mymodel.sigma_psi_bodies[ibody]);

    }
    else if (baseMLO->mymodel.orientational_prior_mode != NOPRIOR && !(baseMLO->do_skip_align ||baseMLO-> do_skip_rotate))
    {
        // First try if there are some fixed prior angles
        // For multi-body refinements, ignore the original priors and get the refined residual angles from the previous iteration
        RFLOAT prior_rot = DIRECT_A2D_ELEM(baseMLO->exp_metadata, op.metadata_offset, METADATA_ROT_PRIOR);
        RFLOAT prior_tilt = DIRECT_A2D_ELEM(baseMLO->exp_metadata, op.metadata_offset, METADATA_TILT_PRIOR);
        RFLOAT prior_psi = DIRECT_A2D_ELEM(baseMLO->exp_metadata, op.metadata_offset, METADATA_PSI_PRIOR);
        RFLOAT prior_psi_flip_ratio = DIRECT_A2D_ELEM(baseMLO->exp_metadata, op.metadata_offset, METADATA_PSI_PRIOR_FLIP_RATIO);

        bool do_auto_refine_local_searches = (baseMLO->do_auto_refine) && (baseMLO->sampling.healpix_order >= baseMLO->autosampling_hporder_local_searches);
        bool do_classification_local_searches = (! baseMLO->do_auto_refine) && (baseMLO->mymodel.orientational_prior_mode == PRIOR_ROTTILT_PSI)
                                                && (baseMLO->mymodel.sigma2_rot > 0.) && (baseMLO->mymodel.sigma2_tilt > 0.) && (baseMLO->mymodel.sigma2_psi > 0.);
        bool do_local_angular_searches = (do_auto_refine_local_searches) || (do_classification_local_searches);

        // If there were no defined priors (i.e. their values were 999.), then use the "normal" angles
        // Also do this for local angular searches when not doing helical refinement (e.g. for subtomograms picked on certain geometries)
        // Note that helical refinement deals with priors in a special manner... So leave that untouched...
        if (prior_rot > 998.99 && prior_rot < 999.01 || (!baseMLO->do_helical_refine && do_local_angular_searches && !baseMLO->keep_angular_priors_fixed ) )
            prior_rot = DIRECT_A2D_ELEM(baseMLO->exp_metadata, op.metadata_offset, METADATA_ROT);
        if (prior_tilt > 998.99 && prior_tilt < 999.01 || (!baseMLO->do_helical_refine && do_local_angular_searches && !baseMLO->keep_angular_priors_fixed ) )
            prior_tilt = DIRECT_A2D_ELEM(baseMLO->exp_metadata, op.metadata_offset, METADATA_TILT);
        if (prior_psi > 998.99 && prior_psi < 999.01 || (!baseMLO->do_helical_refine && do_local_angular_searches && !baseMLO->keep_angular_priors_fixed ) )
            prior_psi = DIRECT_A2D_ELEM(baseMLO->exp_metadata, op.metadata_offset, METADATA_PSI);
        if (prior_psi_flip_ratio > 998.99 && prior_psi_flip_ratio < 999.01)
            prior_psi_flip_ratio = 0.5;

        ////////// How does this work now: each particle has a different sampling object?!!!
        // Select only those orientations that have non-zero prior probability

        if (baseMLO->do_helical_refine && baseMLO->mymodel.ref_dim == 3)
        {
            baseMLO->sampling.selectOrientationsWithNonZeroPriorProbabilityFor3DHelicalReconstruction(prior_rot, prior_tilt, prior_psi,
                                                                                                      sqrt(baseMLO->mymodel.sigma2_rot), sqrt(baseMLO->mymodel.sigma2_tilt), sqrt(baseMLO->mymodel.sigma2_psi),
                                                                                                      op.pointer_dir_nonzeroprior, op.directions_prior, op.pointer_psi_nonzeroprior, op.psi_prior,
                                                                                                      do_local_angular_searches, prior_psi_flip_ratio);
        }
        else
        {
            baseMLO->sampling.selectOrientationsWithNonZeroPriorProbability(prior_rot, prior_tilt, prior_psi,
                                                                            sqrt(baseMLO->mymodel.sigma2_rot), sqrt(baseMLO->mymodel.sigma2_tilt), sqrt(baseMLO->mymodel.sigma2_psi),
                                                                            op.pointer_dir_nonzeroprior, op.directions_prior, op.pointer_psi_nonzeroprior, op.psi_prior);
        }

        long int nr_orients = baseMLO->sampling.NrDirections(0, &op.pointer_dir_nonzeroprior) * baseMLO->sampling.NrPsiSamplings(0, &op.pointer_psi_nonzeroprior);
        if (nr_orients == 0)
        {
            std::cerr << " sampling.NrDirections()= " << baseMLO->sampling.NrDirections(0, &op.pointer_dir_nonzeroprior)
                      << " sampling.NrPsiSamplings()= " << baseMLO->sampling.NrPsiSamplings(0, &op.pointer_psi_nonzeroprior) << std::endl;
            REPORT_ERROR("Zero orientations fall within the local angular search. Increase the sigma-value(s) on the orientations!");
        }

    }
    CTOC(accMLO->timer,"nonZeroProb");

    // Helical reconstruction: calculate old_offset in the system of coordinates of the helix, i.e. parallel & perpendicular, depending on psi-angle!
    // For helices do NOT apply old_offset along the direction of the helix (i.e. X-axis) !!
    Matrix1D<RFLOAT> my_old_offset_helix_coords;
    RFLOAT rot_deg = DIRECT_A2D_ELEM(baseMLO->exp_metadata, op.metadata_offset, METADATA_ROT);
    RFLOAT tilt_deg = DIRECT_A2D_ELEM(baseMLO->exp_metadata, op.metadata_offset, METADATA_TILT);
    RFLOAT psi_deg = DIRECT_A2D_ELEM(baseMLO->exp_metadata, op.metadata_offset, METADATA_PSI);
    if ( (baseMLO->do_helical_refine) && (! baseMLO->ignore_helical_symmetry) )
    {
        // Calculate my_old_offset_helix_coords from my_old_offset and psi angle
        transformCartesianAndHelicalCoords(my_old_offset, my_old_offset_helix_coords, rot_deg, tilt_deg, psi_deg, CART_TO_HELICAL_COORDS);
        // We do NOT want to accumulate the offsets in the direction along the helix (which is X in the helical coordinate system!)
        // However, when doing helical local searches, we accumulate offsets
        // Do NOT accumulate offsets in 3D classification of helices
        if ( (! baseMLO->do_skip_align) && (! baseMLO->do_skip_rotate) )
        {
            // TODO: check whether the following lines make sense
            bool do_auto_refine_local_searches = (baseMLO->do_auto_refine) && (baseMLO->sampling.healpix_order >= baseMLO->autosampling_hporder_local_searches);
            bool do_classification_local_searches = (! baseMLO->do_auto_refine) && (baseMLO->mymodel.orientational_prior_mode == PRIOR_ROTTILT_PSI)
                                                    && (baseMLO->mymodel.sigma2_rot > 0.) && (baseMLO->mymodel.sigma2_tilt > 0.) && (baseMLO->mymodel.sigma2_psi > 0.);
            bool do_local_angular_searches = (do_auto_refine_local_searches) || (do_classification_local_searches);
            if (!do_local_angular_searches)
            {
                XX(my_old_offset_helix_coords) = 0.;
            }
        }
        // TODO: Now re-calculate the my_old_offset in the real (or image) system of coordinate (rotate -psi angle)
        transformCartesianAndHelicalCoords(my_old_offset_helix_coords, my_old_offset, rot_deg, tilt_deg, psi_deg, HELICAL_TO_CART_COORDS);
    }
    CTOC(accMLO->timer,"HelicalPrep");

    // ------------------------------------------------------------------------------------------

    my_old_offset.selfROUND(); // Below, this rounded my_old_offset will be applied to the actual images

    // ------------------------------------------------------------------------------------------

    if ( (baseMLO->do_helical_refine) && (! baseMLO->ignore_helical_symmetry) )
    {
        // Transform rounded Cartesian offsets to corresponding helical ones
        transformCartesianAndHelicalCoords(my_old_offset, my_old_offset_helix_coords, rot_deg, tilt_deg, psi_deg, CART_TO_HELICAL_COORDS);
        op.old_offset = my_old_offset_helix_coords;
    }
    else
    {
        // For multi-bodies: store only the old refined offset, not the constant consensus offset or the projected COM of this body
        if (baseMLO->mymodel.nr_bodies > 1)
            op.old_offset = my_refined_ibody_offset;
        else
            op.old_offset = my_old_offset;  // Not doing helical refinement. Rounded Cartesian offsets are stored.
    }

    // Which group do I belong?
    int group_id =baseMLO->mydata.getGroupId(part_id);
    RFLOAT my_pixel_size = baseMLO->mydata.getImagePixelSize(part_id);
    // What is my optics group?
    int optics_group = baseMLO->mydata.getOpticsGroup(part_id);
    bool ctf_premultiplied = baseMLO->mydata.obsModel.getCtfPremultiplied(optics_group);

    FileName fn_img;
    Image<RFLOAT> img, rec_img;
    if (!baseMLO->mydata.getImageNameOnScratch(part_id, fn_img))
    {
        std::istringstream split(baseMLO->exp_fn_img);
        for (int i = 0; i <= op.metadata_offset; i++)
            getline(split, fn_img);
    }
    sp.current_img = fn_img;

#ifdef _CUDA_ENABLED
    // H14-S1 (src/acc/cuda/h14_cache.h): this particle's image from the device cache (h14src), or fill its slot (h14fill)
    const XFLOAT *h14src = NULL;
    XFLOAT *h14fill = NULL;
    {
        h14::ImageCache &hc = h14::imageCache();
        if (hc.active() && sizeof(XFLOAT) == sizeof(float) && baseMLO->do_preread_images && baseMLO->do_parallel_disc_io &&
            !op.is_tomo && !accMLO->dataIs3D && sp.nr_images == 1 && !baseMLO->do_helical_refine &&
            !(baseMLO->has_converged && baseMLO->do_use_reconstruct_images) &&
            part_id >= 0 && (size_t) part_id < hc.slot.size() && hc.slot[part_id] >= 0 &&
            (size_t) NZYXSIZE(baseMLO->mydata.particles[part_id].img) == hc.slot_elems)
        {
            const int s = hc.slot[part_id];
            XFLOAT *p = (XFLOAT *) hc.d + (size_t) s * hc.slot_elems;
            if (hc.fill_iter[s] >= 0 && hc.fill_iter[s] < baseMLO->iter)
            {
                h14src = p;   // filled in an earlier E-step (device synchronised since)
                hc.hits++;
            }
            else if (hc.fill_iter[s] < 0)
            {
                h14fill = p;
                hc.fill_iter[s] = baseMLO->iter;
                hc.fills++;
            }
            else
                hc.other++;
        }
        else if (hc.active())
            hc.other++;
    }
#endif

    delete _fts; _fts = new acc_stage_timer::Scope(acc_stage_timer::FT_READ);
    CTIC(accMLO->timer,"readData");
    // Get the image and recimg data
    if (baseMLO->do_parallel_disc_io)
    {

        // If all followers had preread images into RAM: get those now
        if (baseMLO->do_preread_images)
        {

            img().reshape(baseMLO->mydata.particles[part_id].img);
            CTIC(accMLO->timer,"ParaReadPrereadImages");
#ifdef _CUDA_ENABLED
            if (h14src == NULL || h14::imgCacheMode() == 2)   // H14-S1: a cached image needs only the dimensions here
#endif
            FOR_ALL_DIRECT_ELEMENTS_IN_MULTIDIMARRAY(baseMLO->mydata.particles[part_id].img)
            {
                DIRECT_MULTIDIM_ELEM(img(), n) = (RFLOAT)DIRECT_MULTIDIM_ELEM(baseMLO->mydata.particles[part_id].img, n);
            }
            CTOC(accMLO->timer,"ParaReadPrereadImages");
        }
        else
        {
            if (accMLO->dataIs3D)
            {
                CTIC(accMLO->timer,"ParaRead3DImages");
                img.read(fn_img);
                img().setXmippOrigin();
                CTOC(accMLO->timer,"ParaRead3DImages");
            }
            else
            {
                CTIC(accMLO->timer,"ParaRead2DImages");
                img() = baseMLO->exp_imgs[op.metadata_offset];
                CTOC(accMLO->timer,"ParaRead2DImages");
            }
        }
        if (baseMLO->has_converged && baseMLO->do_use_reconstruct_images)
        {
            FileName fn_recimg;
            std::istringstream split2(baseMLO->exp_fn_recimg);
            // Get the right line in the exp_fn_img string
            for (int i = 0; i <= op.metadata_offset; i++)
                getline(split2, fn_recimg);
            rec_img.read(fn_recimg);
            rec_img().setXmippOrigin();
        }
    }
    else
    {
        // Unpack the image from the imagedata
        if (accMLO->dataIs3D || op.is_tomo) REPORT_ERROR("BUG: STA should always use parallel disc IO");

        CTIC(accMLO->timer,"Read2DImages");
        img().resize(baseMLO->image_full_size[optics_group], baseMLO->image_full_size[optics_group]);
        FOR_ALL_DIRECT_ELEMENTS_IN_ARRAY2D(img())
            {
                DIRECT_A2D_ELEM(img(), i, j) = DIRECT_A3D_ELEM(baseMLO->exp_imagedata, op.metadata_offset, i, j);
            }
        img().setXmippOrigin();
        if (baseMLO->has_converged && baseMLO->do_use_reconstruct_images)
        {

            /// TODO: this will be WRONG for multi-image particles, but I guess that's not going to happen anyway...
            int my_nr_particles = baseMLO->exp_my_last_part_id - baseMLO->exp_my_first_part_id + 1;
            if (op.is_tomo) REPORT_ERROR("ERROR: you can not use reconstruct images for 2Dstack-subtomograms!");

            rec_img().resize(baseMLO->image_full_size[optics_group], baseMLO->image_full_size[optics_group]);
            FOR_ALL_DIRECT_ELEMENTS_IN_ARRAY2D(rec_img())
                {
                    DIRECT_A2D_ELEM(rec_img(), i, j) = DIRECT_A3D_ELEM(baseMLO->exp_imagedata, my_nr_particles + op.metadata_offset, i, j);
                }
            rec_img().setXmippOrigin();
        }
        CTOC(accMLO->timer,"Read2DImages");

    }
    CTOC(accMLO->timer,"readData");
    delete _fts; _fts = new acc_stage_timer::Scope(acc_stage_timer::FT_PREP);

    MultidimArray<RFLOAT> wholestack;
    if (op.is_tomo) wholestack=img();

    for (int img_id = 0; img_id < sp.nr_images; img_id++)
	{
		CTIC(accMLO->timer,"init");
		MultidimArray<Complex > Fimg;
		MultidimArray<Complex > Faux;
		MultidimArray<RFLOAT> Fctf, FstMulti;

        // For 2D stacks in subtomogram averaging:
        if (op.is_tomo)
        {
            MultidimArray<RFLOAT> my_img;
            wholestack.getImage(img_id, my_img);
            img() = my_img;
        }

		// ------------------------------------------------------------------------------------------

		size_t current_size_x = baseMLO->image_current_size[optics_group] / 2 + 1;
		size_t current_size_y = baseMLO->image_current_size[optics_group];
		size_t current_size_z = (accMLO->dataIs3D) ? baseMLO->image_current_size[optics_group] : 1;
		accMLO->transformer1.setSize(img().xdim,img().ydim,img().zdim);
		Fimg.initZeros(current_size_z, current_size_y, current_size_x);

		// ------------------------------------------------------------------------------------------
#ifdef _HIP_ENABLED
        CTIC(hipMLO->timer,"makeNoiseMask");
#else
		CTIC(cudaMLO->timer,"makeNoiseMask");
#endif
        // Either mask with zeros or noise. Here, make a noise-image that will be optional in the softMask-kernel.
		AccDataTypes::Image<XFLOAT> RandomImage(img(),ptrFactory);

        if (!baseMLO->do_zero_mask) // prepare a acc-side Random image
        {
        		if(RandomImage.is3D())
        				CRITICAL("Noise-masking not supported with acceleration and 3D input: Noise-kernel(s) is hard-coded 2D");

                // Make a F-space image to hold generate and modulate noise
                RandomImage.accAlloc();

                // Set up scalar adjustment factor and random seed
                XFLOAT temp_sigmaFudgeFactor = baseMLO->sigma2_fudge;
                int seed(baseMLO->random_seed + part_id);


    			// Remap mymodel.sigma2_noise[optics_group] onto remapped_sigma2_noise for this images's size and angpix
    			MultidimArray<RFLOAT > remapped_sigma2_noise;
    			remapped_sigma2_noise.initZeros(XSIZE(img())/2+1);
    			RFLOAT remap_image_sizes = (baseMLO->image_full_size[optics_group] * my_pixel_size) / (baseMLO->mymodel.ori_size * baseMLO->mymodel.pixel_size);
    			FOR_ALL_DIRECT_ELEMENTS_IN_ARRAY1D(baseMLO->mymodel.sigma2_noise[optics_group])
    			{
    				int i_remap = ROUND(remap_image_sizes * i);
    				if (i_remap < XSIZE(remapped_sigma2_noise))
    					DIRECT_A1D_ELEM(remapped_sigma2_noise, i_remap) = DIRECT_A1D_ELEM(baseMLO->mymodel.sigma2_noise[optics_group], i);
    			}

#ifdef _HIP_ENABLED
            LAUNCH_PRIVATE_ERROR(hipGetLastError(),accMLO->errorStatus);
#else
            LAUNCH_PRIVATE_ERROR(cudaGetLastError(),accMLO->errorStatus);
#endif
                // construct the noise-image
                AccUtilities::makeNoiseImage<MlClass>(	temp_sigmaFudgeFactor,
                								remapped_sigma2_noise,
												seed,
												accMLO,
												RandomImage,
												RandomImage.is3D());
#ifdef _HIP_ENABLED
            LAUNCH_PRIVATE_ERROR(hipGetLastError(),accMLO->errorStatus);
#else
            LAUNCH_PRIVATE_ERROR(cudaGetLastError(),accMLO->errorStatus);
#endif
        }
#ifdef _HIP_ENABLED
        CTOC(hipMLO->timer,"makeNoiseMask");
#else
        CTOC(cudaMLO->timer,"makeNoiseMask");
#endif

		// ------------------------------------------------------------------------------------------

		CTIC(accMLO->timer,"HelicalPrep");

		/* FIXME :  For some reason the device-allocation inside "selfTranslate" takes a much longer time than expected.
		 * 			I tried moving it up and placing the size under a bunch of if()-cases, but this simply transferred the
		 * 			allocation-cost to that region. /BjoernF,160129
		 */

		// ------------------------------------------------------------------------------------------

		CTIC(accMLO->timer,"TranslateAndNormCorrect");

		AccDataTypes::Image<XFLOAT> d_img(img.data, ptrFactory);
		AccDataTypes::Image<XFLOAT> d_rec_img(img.data, ptrFactory);

		d_img.allAlloc();
		d_img.allInit(0);

        // TODO!: think about applying 3D offsets as 2D shifts to the 2D STA stacks here...
        if (!op.is_tomo)
        {
            XFLOAT normcorr_val = baseMLO->do_norm_correction ? (XFLOAT)(baseMLO->mymodel.avg_norm_correction / normcorr) : 1;
#ifdef _CUDA_ENABLED
            if (h14src != NULL || h14fill != NULL)
                h14TranslateAndNormCorrect(img.data, h14src, h14fill, d_img, normcorr_val,
                                           XX(my_old_offset), YY(my_old_offset),
                                           (accMLO->shiftsIs3D) ? ZZ(my_old_offset) : 0., accMLO->dataIs3D, (long) part_id);
            else
#endif
            AccUtilities::TranslateAndNormCorrect(	img.data,	// input   	host-side 	MultidimArray
                                                    d_img,		// output  	acc-side  	Array
                                                    normcorr_val,
                                                    XX(my_old_offset),
                                                    YY(my_old_offset),
                                                    (accMLO->shiftsIs3D) ? ZZ(my_old_offset) : 0.,
                                                    accMLO->dataIs3D);
#ifdef _HIP_ENABLED
            LAUNCH_PRIVATE_ERROR(hipGetLastError(),accMLO->errorStatus);
#else
            LAUNCH_PRIVATE_ERROR(cudaGetLastError(),accMLO->errorStatus);
#endif

            CTOC(accMLO->timer,"TranslateAndNormCorrect");

            // Set up the UNMASKED image to use for reconstruction, which may be a separate image altogether (rec_img)
            //
            //			d_img has the image information which will be masked
            //
            if(baseMLO->has_converged && baseMLO->do_use_reconstruct_images)
            {
                CTIC(accMLO->timer, "TranslateAndNormCorrect_recImg");
                d_rec_img.allAlloc();
                d_rec_img.allInit(0);
                AccUtilities::TranslateAndNormCorrect(rec_img.data,    // input   	host-side 	MultidimArray
                                                      d_rec_img,        // output  	acc-side  	Array
                                                      normcorr_val,
                                                      XX(my_old_offset),
                                                      YY(my_old_offset),
                                                      (accMLO->shiftsIs3D) ? ZZ(my_old_offset) : 0.,
                                                      accMLO->dataIs3D);
#ifdef _HIP_ENABLED
                LAUNCH_PRIVATE_ERROR(hipGetLastError(),accMLO->errorStatus);
#else
                LAUNCH_PRIVATE_ERROR(cudaGetLastError(),accMLO->errorStatus);
#endif
                CTOC(accMLO->timer, "TranslateAndNormCorrect_recImg");
            }
        }
        else
        {
            // If op.is_tomo: don't translate, nor normalise: just set d_img and d_rec_img from img.data and rec_img.data
            for (unsigned long i = 0; i < img.data.nzyxdim; i++)
                d_img[i] = (XFLOAT) img().data[i];
            d_img.cpToDevice();

            if(baseMLO->has_converged && baseMLO->do_use_reconstruct_images)
            {
                d_rec_img.allAlloc();
                for (unsigned long i = 0; i < rec_img.data.nzyxdim; i++)
                    d_rec_img[i] = (XFLOAT) rec_img().data[i];
                d_rec_img.cpToDevice();
            }
        }

        if(baseMLO->has_converged && baseMLO->do_use_reconstruct_images)
        {

#ifdef _HIP_ENABLED
            CTIC(hipMLO->timer,"normalizeAndTransform_recImg");
#else
            CTIC(cudaMLO->timer,"normalizeAndTransform_recImg");
#endif
            // The image used to reconstruct is not masked, so we transform and beam-tilt it
            AccUtilities::normalizeAndTransformImage<MlClass>(d_rec_img,		// input  acc-side  Array
                                                              Fimg,			// output host-side MultidimArray
                                                              accMLO,
                                                              current_size_x,
                                                              current_size_y,
                                                              current_size_z);
#ifdef _HIP_ENABLED
            LAUNCH_PRIVATE_ERROR(hipGetLastError(),accMLO->errorStatus);
            CTOC(hipMLO->timer,"normalizeAndTransform_recImg");
#else
            LAUNCH_PRIVATE_ERROR(cudaGetLastError(),accMLO->errorStatus);
            CTOC(cudaMLO->timer,"normalizeAndTransform_recImg");
#endif

        }
        else // if we don't have special images, just use the same as for alignment. But do it here, *before masking*
        {
#ifdef _HIP_ENABLED
            CTIC(hipMLO->timer,"normalizeAndTransform_recImg");
#else
            CTIC(cudaMLO->timer,"normalizeAndTransform_recImg");
#endif
            // The image used to reconstruct is not masked, so we transform and beam-tilt it
#ifdef _CUDA_ENABLED
            // H7-S10: keep the device transforms of eligible particles (unmasked here, masked below)
            h7s10::ParticleData *s10pd = NULL;
            if (img_id == 0 && h7s10Eligible(baseMLO, accMLO, op, sp))
            {
                s10pd = new h7s10::ParticleData();
                op.s10 = std::shared_ptr<void>(s10pd, [](void *p) { delete (h7s10::ParticleData *) p; });
                const size_t nF = current_size_x * current_size_y * current_size_z;
                s10pd->fimgNomask.reset(new AccPtr<ACCCOMPLEX>(d_img.make<ACCCOMPLEX>(nF)));
                s10pd->fimg.reset(new AccPtr<ACCCOMPLEX>(d_img.make<ACCCOMPLEX>(nF)));
                s10pd->cy = (int) current_size_y;
                s10pd->cx = (int) current_size_x;
                s10pd->hostValid = !h7s10::skipHost();
            }
#endif
            AccUtilities::normalizeAndTransformImage<MlClass>(	 d_img,		// input  acc-side  Array
                                                                 Fimg,		// output host-side MultidimArray
                                                                 accMLO,
                                                                 current_size_x,
                                                                 current_size_y,
                                                                 current_size_z
#ifdef _CUDA_ENABLED
                                                                 , s10pd ? s10pd->fimgNomask.get() : NULL, s10pd != NULL && h7s10::skipHost()
#endif
                                                                 );
#ifdef _HIP_ENABLED
            LAUNCH_PRIVATE_ERROR(hipGetLastError(),accMLO->errorStatus);
            CTOC(hipMLO->timer,"normalizeAndTransform_recImg");
#else
            LAUNCH_PRIVATE_ERROR(cudaGetLastError(),accMLO->errorStatus);
            CTOC(cudaMLO->timer,"normalizeAndTransform_recImg");
#endif
        }

        // ------------------------------------------------------------------------------------------

        CTIC(accMLO->timer,"selfApplyBeamTilt");
        baseMLO->mydata.obsModel.demodulatePhase(optics_group, Fimg);
        baseMLO->mydata.obsModel.divideByMtf(optics_group, Fimg);
        CTOC(accMLO->timer,"selfApplyBeamTilt");

        op.Fimg_nomask.at(img_id) = Fimg;

        // ------------------------------------------------------------------------------------------

        MultidimArray<RFLOAT> Mnoise;
        bool is_helical_segment = (baseMLO->do_helical_refine) || ((baseMLO->mymodel.ref_dim == 2) && (baseMLO->helical_tube_outer_diameter > 0.));

        // For multibodies: have the mask radius equal to maximum radius within body mask plus the translational offset search range
        RFLOAT my_mask_radius = (baseMLO->mymodel.nr_bodies > 1 ) ?
            (baseMLO->mymodel.max_radius_mask_bodies[ibody] + baseMLO->sampling.offset_range) / my_pixel_size :
            baseMLO->particle_diameter / (2. * my_pixel_size);

        // ------------------------------------------------------------------------------------------

        // We are now done with the unmasked image used for reconstruction.
        // Now make the masked image used for alignment and classification.

        if (is_helical_segment)
        {
            CTIC(accMLO->timer,"applyHelicalMask");

            // download img...
            d_img.cpToHost();
            d_img.streamSync();
            d_img.getHost(img());

            RFLOAT myrot_deg, mytilt_deg, mypsi_deg;
            if (op.is_tomo)
            {
                Matrix2D<RFLOAT> A;
                Euler_angles2matrix(0, tilt_deg, psi_deg, A, false);
                A = baseMLO->mydata.getRotationMatrix(part_id, img_id) * A;
                Euler_matrix2angles(A, myrot_deg, mytilt_deg, mypsi_deg);
            }
            else
            {
                mypsi_deg = psi_deg;
                mytilt_deg = tilt_deg;
            }

            // ...modify img...
            if(baseMLO->do_zero_mask)
            {
                softMaskOutsideMapForHelix(img(), mypsi_deg, mytilt_deg, my_mask_radius,
                                           (baseMLO->helical_tube_outer_diameter / (2. * my_pixel_size)),
                                           baseMLO->width_mask_edge);
            }
            else
            {
                MultidimArray<RFLOAT> Mnoise;
                RandomImage.hostAlloc();
                RandomImage.cpToHost();
                Mnoise.resize(img());
                RandomImage.getHost(Mnoise);
                softMaskOutsideMapForHelix(img(), mypsi_deg, mytilt_deg, my_mask_radius,
                                           (baseMLO->helical_tube_outer_diameter / (2. * my_pixel_size)),
                                           baseMLO->width_mask_edge,
                                           &Mnoise);
            }

            // ... and re-upload img
            d_img.setHost(img());
            d_img.cpToDevice();
            CTOC(accMLO->timer,"applyHelicalMask");
        }
        else // this is not a helical segment
        {
            CTIC(accMLO->timer,"applyMask");

            // Shared parameters for noise/zero masking
            XFLOAT cosine_width = baseMLO->width_mask_edge;
            XFLOAT radius = (XFLOAT) my_mask_radius;
            if (radius < 0)
                radius = ((RFLOAT)img.data.xdim)/2.;
            XFLOAT radius_p = radius + cosine_width;

            // For zero-masking, we need the background-value
#ifndef _CUDA_ENABLED
            XFLOAT bg_val(0.);
#endif
            if(baseMLO->do_zero_mask)
            {
#ifdef _SYCL_ENABLED
				AccPtr<XFLOAT> softMaskSum    = ptrFactory.make<XFLOAT>((size_t)SOFTMASK_BLOCK_SIZE);
				AccPtr<XFLOAT> softMaskSum_bg = ptrFactory.make<XFLOAT>((size_t)SOFTMASK_BLOCK_SIZE);
#else
                AccPtr<XFLOAT> softMaskSum    = ptrFactory.make<XFLOAT>((size_t)SOFTMASK_BLOCK_SIZE, I56_PREP_STREAM(accMLO));
                AccPtr<XFLOAT> softMaskSum_bg = ptrFactory.make<XFLOAT>((size_t)SOFTMASK_BLOCK_SIZE, I56_PREP_STREAM(accMLO));
#endif
                softMaskSum.accAlloc();
                softMaskSum_bg.accAlloc();
                softMaskSum.accInit(0);
                softMaskSum_bg.accInit(0);

                // Calculate the background value
                AccUtilities::softMaskBackgroundValue(
                    d_img,
                    radius,
                    radius_p,
                    cosine_width,
                    softMaskSum,
                    softMaskSum_bg);

#ifdef _HIP_ENABLED
                LAUNCH_PRIVATE_ERROR(hipGetLastError(),accMLO->errorStatus);
#else
            	LAUNCH_PRIVATE_ERROR(cudaGetLastError(),accMLO->errorStatus);
#endif

                // Finalize the background value
#ifdef _CUDA_ENABLED
                AccUtilities::sumToDevice<XFLOAT>(softMaskSum, &(accMLO->devScalars->mask_sum));
                AccUtilities::sumToDevice<XFLOAT>(softMaskSum_bg, &(accMLO->devScalars->mask_sum_bg));
#else
                bg_val = (RFLOAT) AccUtilities::getSumOnDevice<XFLOAT>(softMaskSum_bg) /
                    (RFLOAT) AccUtilities::getSumOnDevice<XFLOAT>(softMaskSum);
#endif
            }

            //avoid kernel-calls warning about null-pointer for RandomImage
            if (baseMLO->do_zero_mask)
                RandomImage.setAccPtr(d_img);

            // Apply a cosine-softened mask, using either the background value or the noise-image outside of the radius
            AccUtilities::cosineFilter(
                d_img,
                baseMLO->do_zero_mask,
                RandomImage,
                radius,
                radius_p,
                cosine_width,
#ifdef _CUDA_ENABLED
                &(accMLO->devScalars->mask_sum), &(accMLO->devScalars->mask_sum_bg));
#else
                bg_val);
#endif

#ifdef _HIP_ENABLED
            LAUNCH_PRIVATE_ERROR(hipGetLastError(),accMLO->errorStatus);
            DEBUG_HANDLE_ERROR(hipStreamSynchronize(hipStreamPerThread));
#else
            LAUNCH_PRIVATE_ERROR(cudaGetLastError(),accMLO->errorStatus);
#endif

            CTOC(accMLO->timer,"applyMask");
        }

        // ------------------------------------------------------------------------------------------

#ifdef _HIP_ENABLED
        CTIC(hipMLO->timer,"normalizeAndTransform");
#else
        CTIC(cudaMLO->timer,"normalizeAndTransform");
#endif
        AccUtilities::normalizeAndTransformImage<MlClass>(	 d_img,		// input
                                                                 Fimg,		// output
                                                                 accMLO,
                                                                 current_size_x,
                                                                 current_size_y,
                                                                 current_size_z
#ifdef _CUDA_ENABLED
                                                                 , (img_id == 0 && h7s10::get(op.s10) != NULL) ? h7s10::get(op.s10)->fimg.get() : NULL,   // H7-S10
                                                                 img_id == 0 && h7s10::get(op.s10) != NULL && h7s10::skipHost()
#endif
                                                                 );
#ifdef _HIP_ENABLED
        LAUNCH_PRIVATE_ERROR(hipGetLastError(),accMLO->errorStatus);
        CTOC(hipMLO->timer,"normalizeAndTransform");
#else
        LAUNCH_PRIVATE_ERROR(cudaGetLastError(),accMLO->errorStatus);
        CTOC(cudaMLO->timer,"normalizeAndTransform");
#endif

        // ------------------------------------------------------------------------------------------

        delete _fts; _fts = new acc_stage_timer::Scope(acc_stage_timer::FT_POWER);
        CTIC(accMLO->timer,"powerClass");
        // Store the power_class spectrum of the whole image (to fill sigma2_noise between current_size and full_size
        if (baseMLO->image_current_size[optics_group] < baseMLO->image_full_size[optics_group])
        {
#ifdef _SYCL_ENABLED
			AccPtr<XFLOAT> spectrumAndXi2 = ptrFactory.make<XFLOAT>((size_t)((baseMLO->image_full_size[optics_group]/2+1)+1));
#else
            AccPtr<XFLOAT> spectrumAndXi2 = ptrFactory.make<XFLOAT>((size_t)((baseMLO->image_full_size[optics_group]/2+1)+1), I56_PREP_STREAM(accMLO)); // last +1 is the Xi2, to remove an expensive memcpy
#endif
            spectrumAndXi2.allAlloc();
            spectrumAndXi2.accInit(0);

            int gridSize = CEIL((float)(accMLO->transformer1.fouriers.getSize()) / (float)POWERCLASS_BLOCK_SIZE);
            if(accMLO->dataIs3D)
                AccUtilities::powerClass<true>(gridSize,POWERCLASS_BLOCK_SIZE,
                                               ~accMLO->transformer1.fouriers,
                                               ~spectrumAndXi2,
                                               accMLO->transformer1.fouriers.getSize(),
                                               spectrumAndXi2.getSize()-1,
                                               accMLO->transformer1.xFSize,
                                               accMLO->transformer1.yFSize,
                                               accMLO->transformer1.zFSize,
                                               (baseMLO->image_current_size[optics_group]/2)+1, // note: NOT baseMLO->image_full_size[optics_group]/2+1
                                               &(~spectrumAndXi2)[spectrumAndXi2.getSize()-1],
#ifdef _HIP_ENABLED
                                               hipStreamPerThread); // last element is the hihgres_Xi2
#else
                                               spectrumAndXi2.getStream()); // last element is the hihgres_Xi2
#endif
        else
            AccUtilities::powerClass<false>(gridSize,POWERCLASS_BLOCK_SIZE,
                                            ~accMLO->transformer1.fouriers,
                                            ~spectrumAndXi2,
                                            accMLO->transformer1.fouriers.getSize(),
                                            spectrumAndXi2.getSize()-1,
                                            accMLO->transformer1.xFSize,
                                            accMLO->transformer1.yFSize,
                                            accMLO->transformer1.zFSize,
                                            (baseMLO->image_current_size[optics_group]/2)+1, // note: NOT baseMLO->image_full_size[optics_group]/2+1
                                            &(~spectrumAndXi2)[spectrumAndXi2.getSize()-1], // last element is the hihgres_Xi2
#ifdef _HIP_ENABLED
                                            hipStreamPerThread); // last element is the hihgres_Xi2
#else
                                            spectrumAndXi2.getStream()); // last element is the hihgres_Xi2
#endif

#ifdef _CUDA_ENABLED
    LAUNCH_PRIVATE_ERROR(cudaGetLastError(),accMLO->errorStatus);
#elif _HIP_ENABLED
    LAUNCH_PRIVATE_ERROR(hipGetLastError(),accMLO->errorStatus);
#endif

			spectrumAndXi2.cpToHost();
			spectrumAndXi2.streamSync();

			op.power_img.at(img_id).resize(baseMLO->image_full_size[optics_group]/2 + 1);

			for (int i = 0; i<(spectrumAndXi2.getSize()-1); i ++)
				op.power_img.at(img_id).data[i] = spectrumAndXi2[i];
			op.highres_Xi2_img.at(img_id) = spectrumAndXi2[spectrumAndXi2.getSize()-1];
		}
		else
		{
			op.highres_Xi2_img.at(img_id) = 0.;
		}
		CTOC(accMLO->timer,"powerClass");

		delete _fts; _fts = new acc_stage_timer::Scope(acc_stage_timer::FT_CTFC);
		Fctf.resize(Fimg);

		auto *cache = acc_ctf_cache::active();
		if (cache)
		{
			const auto &obs = baseMLO->mydata.obsModel;
			using acc_ctf_cache_key::Scope;
			const auto reason = acc_ctf_cache_key::scope(baseMLO->do_ctf_correction, accMLO->dataIs3D,
				op.is_tomo, sp.nr_images == 1, baseMLO->do_ctf_padding, ctf_premultiplied,
				obs.hasEvenZernike, obs.hasMagMatrices, ZSIZE(Fctf) == 1 && NSIZE(Fctf) == 1 &&
				XSIZE(Fctf) > 0 && YSIZE(Fctf) > 0);
			if (reason != Scope::eligible)
			{
				cache->exclude(reason);
				cache = nullptr;
			}
		}
		// Now calculate the actual CTF
		if (baseMLO->do_ctf_correction)
		{
			if (accMLO->dataIs3D)
			{
				Image<RFLOAT> Ictf;
				if (baseMLO->do_parallel_disc_io)
				{
					CTIC(accMLO->timer,"CTFRead3D_disk");
					// Read CTF-image from disc
					FileName fn_ctf;
					if (!baseMLO->mydata.getImageNameOnScratch(part_id, fn_ctf, true))
					{
						std::istringstream split(baseMLO->exp_fn_ctf);
						// Get the right line in the exp_fn_img string
						for (int i = 0; i <= op.metadata_offset; i++)
							getline(split, fn_ctf);
					}
					Ictf.read(fn_ctf);
					CTOC(accMLO->timer,"CTFRead3D_disk");
				}
				else
				{
					CTIC(accMLO->timer,"CTFRead3D_array");
					// Unpack the CTF-image from the exp_imagedata array
					Ictf().resize(baseMLO->image_full_size[optics_group], baseMLO->image_full_size[optics_group], baseMLO->image_full_size[optics_group]);
					FOR_ALL_DIRECT_ELEMENTS_IN_ARRAY3D(Ictf())
					{
						DIRECT_A3D_ELEM(Ictf(), k, i, j) = DIRECT_A3D_ELEM(baseMLO->exp_imagedata, baseMLO->image_full_size[optics_group] + k, i, j);
					}
					CTOC(accMLO->timer,"CTFRead3D_array");
				}
				// Set the CTF-image in Fctf
				CTIC(accMLO->timer,"CTFSet3D_array");
				baseMLO->get3DCTFAndMulti(Ictf(), Fctf, FstMulti, ctf_premultiplied);
				CTOC(accMLO->timer,"CTFSet3D_array");
			}
			else
			{
				CTIC(accMLO->timer,"CTFRead2D");
				CTF ctf;

                if (op.is_tomo)
                    ctf.setValuesByGroup(
                        &(baseMLO->mydata).obsModel, optics_group,
                        baseMLO->mydata.particles[part_id].images[img_id].defU,
                        baseMLO->mydata.particles[part_id].images[img_id].defV,
                        baseMLO->mydata.particles[part_id].images[img_id].defAngle,
                        baseMLO->mydata.particles[part_id].images[img_id].bfactor,
                        baseMLO->mydata.particles[part_id].images[img_id].scale,
                        baseMLO->mydata.particles[part_id].images[img_id].phase_shift,
                        baseMLO->mydata.particles[part_id].images[img_id].dose);
                else
                    ctf.setValuesByGroup(
                        &(baseMLO->mydata).obsModel, optics_group,
                        DIRECT_A2D_ELEM(baseMLO->exp_metadata, op.metadata_offset, METADATA_CTF_DEFOCUS_U),
                        DIRECT_A2D_ELEM(baseMLO->exp_metadata, op.metadata_offset, METADATA_CTF_DEFOCUS_V),
                        DIRECT_A2D_ELEM(baseMLO->exp_metadata, op.metadata_offset, METADATA_CTF_DEFOCUS_ANGLE),
                        DIRECT_A2D_ELEM(baseMLO->exp_metadata, op.metadata_offset, METADATA_CTF_BFACTOR),
                        DIRECT_A2D_ELEM(baseMLO->exp_metadata, op.metadata_offset, METADATA_CTF_KFACTOR),
                        DIRECT_A2D_ELEM(baseMLO->exp_metadata, op.metadata_offset, METADATA_CTF_PHASE_SHIFT),
                        -1.);

				auto produce = [&] {
					ctf.getFftwImage(Fctf, baseMLO->image_full_size[optics_group], baseMLO->image_full_size[optics_group], my_pixel_size,
						baseMLO->ctf_phase_flipped, baseMLO->only_flip_phases, baseMLO->intact_ctf_first_peak, true, baseMLO->do_ctf_padding);
				};

				if (cache)
				{
					const auto box = uint64_t(baseMLO->image_full_size[optics_group]);
					using namespace acc_ctf_cache_key;
					const auto flags = DAMPING |
						(baseMLO->ctf_phase_flipped ? PHASE_FLIPPED : 0u) |
						(baseMLO->only_flip_phases ? ONLY_FLIP_PHASES : 0u) |
						(baseMLO->intact_ctf_first_peak ? INTACT_FIRST_PEAK : 0u);
					// Use the CTF object's actual inputs, including resolved optics values.
					const acc_ctf_cache_key::Key key{
						box, box, uint64_t(XSIZE(Fctf)), uint64_t(YSIZE(Fctf)), uint64_t(ZSIZE(Fctf)), uint64_t(NSIZE(Fctf)),
						uint64_t(optics_group), uint64_t(group_id), flags, acc_ctf_cache_key::value_bits(my_pixel_size),
						acc_ctf_cache_key::value_bits(ctf.DeltafU), acc_ctf_cache_key::value_bits(ctf.DeltafV), acc_ctf_cache_key::value_bits(ctf.azimuthal_angle),
						acc_ctf_cache_key::value_bits(ctf.Bfac), acc_ctf_cache_key::value_bits(ctf.scale), acc_ctf_cache_key::value_bits(ctf.phase_shift),
						acc_ctf_cache_key::value_bits(ctf.kV), acc_ctf_cache_key::value_bits(ctf.Cs), acc_ctf_cache_key::value_bits(ctf.Q0), acc_ctf_cache_key::value_bits(ctf.dose)};
					const size_t bytes = size_t(NZYXSIZE(Fctf)) * sizeof(RFLOAT);
					if (cache) cache->fill(key, MULTIDIM_ARRAY(Fctf), bytes, produce);
					else produce();
				}
				else produce();

                                // SHWS 13feb2020: when using CTF-premultiplied, from now on use the normal kernels, but replace ctf by ctf^2
				if (ctf_premultiplied)
				{
					FOR_ALL_DIRECT_ELEMENTS_IN_MULTIDIMARRAY(Fctf)
					{
						DIRECT_MULTIDIM_ELEM(Fctf, n) *= DIRECT_MULTIDIM_ELEM(Fctf, n);
					}
				}


				CTOC(accMLO->timer,"CTFRead2D");
			}
		}
		else
		{
			Fctf.initConstant(1.);
		}
		CTOC(accMLO->timer,"ctfCorr");

		delete _fts; _fts = new acc_stage_timer::Scope(acc_stage_timer::FT_REST);
		CTIC(accMLO->timer,"selfApplyBeamTilt");
		baseMLO->mydata.obsModel.demodulatePhase(optics_group, Fimg);
		baseMLO->mydata.obsModel.divideByMtf(optics_group, Fimg);
		CTOC(accMLO->timer,"selfApplyBeamTilt");

		// Store Fimg and Fctf
		op.Fimg.at(img_id) = Fimg;
		op.Fctf.at(img_id) = Fctf;
#ifdef _CUDA_ENABLED
		if (img_id == 0 && h7s10::get(op.s10) != NULL)
		{
			// H7-S10: the particle's CTF goes to the device once (double, current size); the passes window it there
			h7s10::ParticleData *pd = h7s10::get(op.s10);
			if ((size_t) NZYXSIZE(op.Fctf.at(0)) == (size_t) pd->cy * pd->cx && YSIZE(op.Fctf.at(0)) == pd->cy)
			{
				pd->fctf.reset(new AccPtr<double>(ptrFactory.make<double>((size_t) NZYXSIZE(op.Fctf.at(0)))));
				pd->fctf->deviceAlloc();
				pd->fctf->cpToDevice((double *) MULTIDIM_ARRAY(op.Fctf.at(0)));
				// the transforms were written on the prep stream and host-synchronised (normalizeAndTransformImage);
				// their readers run on the factory stream, so their deferred free is ordered on that stream
				pd->fimg->setStream(pd->fctf->getStream());
				pd->fimgNomask->setStream(pd->fctf->getStream());
			}
			else
			{
				h7s10EnsureHost(op);   // cannot happen for 2D particles; keep the host path consistent anyway
				op.s10.reset();
			}
		}
#endif

		// Correct images and CTFs by Multiplicity, if required, and store it
		if ( NZYXSIZE(FstMulti) > 0 )
		{
			baseMLO->applySubtomoCorrection(op.Fimg.at(img_id), op.Fimg_nomask.at(img_id), op.Fctf.at(img_id), FstMulti);
			op.FstMulti = FstMulti;
		}

		// If we're doing multibody refinement, now subtract projections of the other bodies from both the masked and the unmasked particle
		if (baseMLO->mymodel.nr_bodies > 1)
		{
			MultidimArray<Complex> Fsum_obody;
			Fsum_obody.initZeros(Fimg);

			// I72-G2: the stock tail (CTF, subtraction, masked FFT pair, refined-offset shift) as a function of its three
			// arrays, so that RELION_I72_DEV=2 can replay it on copies
			auto i72_host_tail = [&](MultidimArray<Complex> &Fsum_obody, MultidimArray<Complex> &i72_fimg,
			                         MultidimArray<Complex> &i72_fimg_nomask)
			{
			// Now that we have all the summed projections of the obodies, apply CTF, masks etc
			// Apply the CTF to this reference projection
			if (baseMLO->do_ctf_correction)
			{
				FOR_ALL_DIRECT_ELEMENTS_IN_MULTIDIMARRAY(Fsum_obody)
				{
					DIRECT_MULTIDIM_ELEM(Fsum_obody, n) *= DIRECT_MULTIDIM_ELEM(Fctf, n);
				}

				// Also do phase modulation, for beam tilt correction and other asymmetric aberrations
				baseMLO->mydata.obsModel.demodulatePhase(optics_group, Fsum_obody, true); // true means do_modulate_instead
				baseMLO->mydata.obsModel.divideByMtf(optics_group, Fsum_obody, true); // true means do_multiply_instead

			}

			// Subtract the other-body FT from the current image FT
			// First the unmasked one, which will be used for reconstruction
			// Only do this if the flag below is true. Otherwise, use the original particles for reconstruction
			if (baseMLO->do_reconstruct_subtracted_bodies)
				i72_fimg_nomask -= Fsum_obody;

			// For the masked one, have to mask outside the circular mask to prevent negative values outside the mask in the subtracted image!
			const int i72 = i72HostSubMode();
			MultidimArray<Complex> i72_ref;
			if (i72 == 2)
				i72_ref = Fsum_obody;
			if (i72 == 0 || i72 == 2)
			{
				MultidimArray<Complex> &F = (i72 == 2) ? i72_ref : Fsum_obody;
				CenterFFTbySign(F);
				windowFourierTransform(F, Faux, baseMLO->image_full_size[optics_group]);
				accMLO->transformer.inverseFourierTransform(Faux, img());

				softMaskOutsideMap(img(), my_mask_radius, (RFLOAT)baseMLO->width_mask_edge);

				// And back to Fourier space now
				accMLO->transformer.FourierTransform(img(), Faux);
				windowFourierTransform(Faux, F, baseMLO->image_current_size[optics_group]);
				CenterFFTbySign(F);
			}
			if (i72 != 0)
			{
				// I72-H1: same steps on a per-worker scratch array (plans reused) with the cached soft-mask geometry
				thread_local MultidimArray<RFLOAT> i72_img;
				if (!i72_img.sameShape(img()))
					i72_img.resize(img());
				i72_img.xinit = img().xinit; i72_img.yinit = img().yinit; i72_img.zinit = img().zinit;
				CenterFFTbySign(Fsum_obody);
				windowFourierTransform(Fsum_obody, Faux, baseMLO->image_full_size[optics_group]);
				accMLO->transformer.inverseFourierTransform(Faux, i72_img);
				i72SoftMaskOutsideMap(i72_img, my_mask_radius, (RFLOAT)baseMLO->width_mask_edge);
				accMLO->transformer.FourierTransform(i72_img, Faux);
				windowFourierTransform(Faux, Fsum_obody, baseMLO->image_current_size[optics_group]);
				CenterFFTbySign(Fsum_obody);
				if (i72 == 2)
				{
					if (!i72_ref.sameShape(Fsum_obody) || std::memcmp(MULTIDIM_ARRAY(i72_ref), MULTIDIM_ARRAY(Fsum_obody),
					                                                  MULTIDIM_SIZE(Fsum_obody) * sizeof(Complex)) != 0)
						REPORT_ERROR("I72_CHECK: masked other-body sum differs from the stock code");
					static std::atomic<long> n_ok(0);
					const long q = ++n_ok;
					if ((q & (q - 1)) == 0)
						std::cerr << " I72_CHECK ok " << q << std::endl;
				}
			}

			// Subtract the other-body FT from the masked exp_Fimgs
			i72_fimg -= Fsum_obody;

			// 23jul17: NEW: as we haven't applied the (nonROUNDED!!)  my_refined_ibody_offset yet, do this now in the FourierTransform
			Faux = i72_fimg;
			shiftImageInFourierTransform(Faux, i72_fimg, (RFLOAT)baseMLO->image_full_size[optics_group],
					XX(my_refined_ibody_offset), YY(my_refined_ibody_offset),
                    (accMLO->shiftsIs3D) ? ZZ(my_refined_ibody_offset) : 0);
			Faux = i72_fimg_nomask;
			shiftImageInFourierTransform(Faux, i72_fimg_nomask, (RFLOAT)baseMLO->image_full_size[optics_group],
					XX(my_refined_ibody_offset), YY(my_refined_ibody_offset),
                    (accMLO->shiftsIs3D) ? ZZ(my_refined_ibody_offset) : 0);
			};
			bool i72d_done = false;

			// I72-G1: the other-body sum on the GPU (src/acc/cuda/i72_obody.cuh); the host loop below is the stock
			// producer, used when RELION_I72_GPU=0, for ineligible inputs, and as the reference in mode 2
			bool i72g_done = false;
			int i72g_mode = 0;
			MultidimArray<Complex> i72g_gpu;
#if defined(_CUDA_ENABLED) && !defined(PROJECTOR_NO_TEXTURES)
			i72g::Bodies i72g_B;
			int i72g_k = 0;
			i72g_mode = i72g::mode();
			if (i72g_mode != 0 && !op.is_tomo && !accMLO->shiftsIs3D && Fimg.getDim() == 2 && sizeof(RFLOAT) == sizeof(double))
			{
				i72g::Bodies &B = i72g_B;
				B.n = 0;
				bool ok = true;
				for (int obody = 0; ok && obody < baseMLO->mymodel.nr_bodies; obody++)
				{
					if (obody == ibody)
						continue;
					// the same expressions as the host loop below
					int ocol_rot  = 0 + METADATA_LINE_LENGTH_BEFORE_BODIES + (obody) * METADATA_NR_BODY_PARAMS;
					int ocol_tilt = 1 + METADATA_LINE_LENGTH_BEFORE_BODIES + (obody) * METADATA_NR_BODY_PARAMS;
					int ocol_psi  = 2 + METADATA_LINE_LENGTH_BEFORE_BODIES + (obody) * METADATA_NR_BODY_PARAMS;
					int ocol_xoff = 3 + METADATA_LINE_LENGTH_BEFORE_BODIES + (obody) * METADATA_NR_BODY_PARAMS;
					int ocol_yoff = 4 + METADATA_LINE_LENGTH_BEFORE_BODIES + (obody) * METADATA_NR_BODY_PARAMS;
					Matrix2D<RFLOAT> Aresi,  Abody;
					Euler_angles2matrix(DIRECT_A2D_ELEM(baseMLO->exp_metadata, op.metadata_offset, ocol_rot),
										DIRECT_A2D_ELEM(baseMLO->exp_metadata, op.metadata_offset, ocol_tilt),
										DIRECT_A2D_ELEM(baseMLO->exp_metadata, op.metadata_offset, ocol_psi), Aresi, false);
					Abody = Aori * (baseMLO->mymodel.orient_bodies[obody]).transpose() * baseMLO->A_rot90 * Aresi * baseMLO->mymodel.orient_bodies[obody];
					Abody = baseMLO->mydata.obsModel.applyAnisoMag(Abody, optics_group);
					Abody = baseMLO->mydata.obsModel.applyScaleDifference(Abody, optics_group, baseMLO->mymodel.ori_size, baseMLO->mymodel.pixel_size);
					int oobody = DIRECT_A2D_ELEM(baseMLO->mymodel.pointer_body_overlap, ibody, obody);
					const Projector &P = baseMLO->mymodel.PPref[oobody];
					const AccProjector &D = accMLO->bundle->projectors[oobody];
					if (B.n >= i72g::MAXB || P.interpolator != TRILINEAR || P.data_dim != 2 || P.ref_dim != 3 ||
					    (D.i72RealTex() == 0 && D.i72CplxTex() == 0) || D.i72X() != (int)XSIZE(P.data) || D.i72Y() != (int)YSIZE(P.data) ||
					    D.i72Z() != (int)ZSIZE(P.data) || D.i72InitY() != (int)STARTINGY(P.data) ||
					    D.i72InitZ() != (int)STARTINGZ(P.data))
					{
						ok = false;
						break;
					}
					Matrix2D<RFLOAT> Ainv = Abody.inv();
					Ainv *= (RFLOAT)P.padding_factor;
					i72g::Body &b = B.b[B.n++];
					b.a00 = Ainv(0,0); b.a01 = Ainv(0,1);
					b.a10 = Ainv(1,0); b.a11 = Ainv(1,1);
					b.a20 = Ainv(2,0); b.a21 = Ainv(2,1);
					const int r_max_ref = P.r_max * P.padding_factor;
					const int r_max_ref_2 = r_max_ref * r_max_ref;
					b.rmax2 = r_max_ref_2;
					b.re = D.i72RealTex();
					b.im = D.i72ImagTex();
					b.cplx = D.i72CplxTex();
					b.xdim = XSIZE(P.data); b.ydim = YSIZE(P.data); b.zdim = ZSIZE(P.data);
					b.yinit = STARTINGY(P.data); b.zinit = STARTINGZ(P.data);
					Matrix1D<RFLOAT> other_projected_com(2);
					other_projected_com = Aori * (baseMLO->mymodel.com_bodies[obody]);
					other_projected_com.resize(2);
					other_projected_com -= my_old_offset_ori;
					XX(other_projected_com) -= DIRECT_A2D_ELEM(baseMLO->exp_metadata, op.metadata_offset, ocol_xoff);
					YY(other_projected_com) -= DIRECT_A2D_ELEM(baseMLO->exp_metadata, op.metadata_offset, ocol_yoff);
					other_projected_com += my_old_offset;
					RFLOAT xshift = XX(other_projected_com), yshift = YY(other_projected_com);
					const RFLOAT oridim = (RFLOAT)baseMLO->image_full_size[optics_group];
					xshift /= -oridim;
					yshift /= -oridim;
					b.xs = xshift;
					b.ys = yshift;
					b.noshift = (ABS(xshift) < XMIPP_EQUAL_ACCURACY && ABS(yshift) < XMIPP_EQUAL_ACCURACY) ? 1 : 0;
				}
				if (ok)
				{
					const int Y = YSIZE(Fsum_obody), X = XSIZE(Fsum_obody);
					MultidimArray<Complex> &dst = (i72g_mode >= 2) ? i72g_gpu : Fsum_obody;
					if (i72g_mode >= 2)
						i72g_gpu.initZeros(Fimg);
					AccPtr<double> d = ptrFactory.make<double>((size_t)2 * Y * X);
					d.setHostPtr((double *)MULTIDIM_ARRAY(dst));
					d.deviceAlloc();
					const int nthr = 128;
					i72g::obody_sum<<<(Y * X + nthr - 1) / nthr, nthr, 0, d.getStream()>>>(~d, Y, X, B);
					LAUNCH_HANDLE_ERROR(cudaGetLastError());
					i72g_done = true;
					// I72-G2: the rest of the subtraction on the device (i72_obody.cuh); host tail otherwise
					const int dmode = i72g::devMode();
					const int Yf = baseMLO->image_full_size[optics_group];
					const bool do_ctf = baseMLO->do_ctf_correction;
					const bool dev_ok = dmode != 0 && i72g_mode == 1 && !baseMLO->mydata.obsModel.hasOddZernike &&
					                    !baseMLO->mydata.obsModel.hasMultipleMtfs && Yf % 2 == 0 && Y % 2 == 0 && Yf >= Y &&
					                    X == Y / 2 + 1 && op.Fimg.at(img_id).sameShape(Fsum_obody) &&
					                    op.Fimg_nomask.at(img_id).sameShape(Fsum_obody) &&
					                    (!do_ctf || (long)NZYXSIZE(Fctf) == (long)Y * X);
					i72g::FftPair *fp = dev_ok ? i72g::plans(Yf) : NULL;
					RFLOAT i72_radius = my_mask_radius;
					if (i72_radius < 0)
						i72_radius = (RFLOAT)Yf / 2.;
					i72g::MaskTab *mt = (dev_ok && fp != NULL) ? i72g::maskTab(Yf, i72_radius, (RFLOAT)baseMLO->width_mask_edge) : NULL;
					if (dev_ok && fp != NULL && mt != NULL)
					{
						MultidimArray<Complex> chk_img, chk_nomask;
						if (dmode == 2)
						{
							d.cpToHost();
							d.streamSync();
							chk_img = op.Fimg.at(img_id);
							chk_nomask = op.Fimg_nomask.at(img_id);
						}
						const cudaStream_t st = d.getStream();
						const int Xf = Yf / 2 + 1;
						const int par = (int)((STARTINGY(Fsum_obody) + STARTINGX(Fsum_obody)) & 1);
						AccPtr<double> dctf = ptrFactory.make<double>(do_ctf ? (size_t)Y * X : (size_t)1);
						AccPtr<double> dimg = ptrFactory.make<double>((size_t)2 * Y * X);
						AccPtr<double> dnom = ptrFactory.make<double>((size_t)2 * Y * X);
						AccPtr<double> dfull = ptrFactory.make<double>((size_t)2 * Yf * Xf);
						AccPtr<double> dreal = ptrFactory.make<double>((size_t)Yf * Yf);
						AccPtr<double> dbg = ptrFactory.make<double>((size_t)1);
						dimg.setHostPtr((double *)MULTIDIM_ARRAY(op.Fimg.at(img_id)));
						dnom.setHostPtr((double *)MULTIDIM_ARRAY(op.Fimg_nomask.at(img_id)));
						dctf.deviceAlloc(); dimg.deviceAlloc(); dnom.deviceAlloc(); dfull.deviceAlloc(); dreal.deviceAlloc(); dbg.deviceAlloc();
						if (do_ctf)
						{
							dctf.setHostPtr((double *)MULTIDIM_ARRAY(Fctf));
							dctf.cpToDevice();
						}
						dimg.cpToDevice();
						dnom.cpToDevice();
						HANDLE_ERROR(cudaMemsetAsync(~dfull, 0, (size_t)2 * Yf * Xf * sizeof(double), st));
						i72g::dev_ctf_window_up<<<(Y * X + nthr - 1) / nthr, nthr, 0, st>>>(~d, do_ctf ? ~dctf : NULL, ~dfull, Y, X, Yf, Xf, par);
						LAUNCH_HANDLE_ERROR(cudaGetLastError());
						cufftSetStream(fp->inv, st);
						cufftSetStream(fp->fwd, st);
						if (cufftExecZ2D(fp->inv, (cufftDoubleComplex *)~dfull, ~dreal) != CUFFT_SUCCESS)
							REPORT_ERROR("I72-G2: cufftExecZ2D failed");
						if (mt->n > 0)
						{
							// stock softMaskOutsideMap through the cached geometry (i72_obody.cuh MaskTab)
							i72g::dev_mask_partial<<<i72g::MASK_NB, 256, 0, st>>>(~dreal, mt->idx, mt->rc, mt->n, mt->part);
							i72g::dev_mask_final<<<1, i72g::MASK_NB, 0, st>>>(mt->part, mt->sum_rc, ~dbg);
							i72g::dev_mask_apply_tab<<<(mt->n + 255) / 256, 256, 0, st>>>(~dreal, mt->idx, mt->rc, mt->n, ~dbg);
							LAUNCH_HANDLE_ERROR(cudaGetLastError());
						}
						if (cufftExecD2Z(fp->fwd, ~dreal, (cufftDoubleComplex *)~dfull) != CUFFT_SUCCESS)
							REPORT_ERROR("I72-G2: cufftExecD2Z failed");
						RFLOAT sx = XX(my_refined_ibody_offset), sy = YY(my_refined_ibody_offset);
						const RFLOAT oridim = (RFLOAT)baseMLO->image_full_size[optics_group];
						sx /= -oridim;
						sy /= -oridim;
						const int noshift = (ABS(sx) < XMIPP_EQUAL_ACCURACY && ABS(sy) < XMIPP_EQUAL_ACCURACY) ? 1 : 0;
						i72g::dev_window_down_subtract<<<(Y * X + nthr - 1) / nthr, nthr, 0, st>>>(~dfull, Yf, Xf,
								(double)((unsigned long)Yf * (unsigned long)Yf), ~d, ~dimg, ~dnom, Y, X, par,
								baseMLO->do_reconstruct_subtracted_bodies ? 1 : 0, sx, sy, noshift);
						LAUNCH_HANDLE_ERROR(cudaGetLastError());
						dimg.cpToHost();
						dnom.cpToHost();
						dimg.streamSync();
						i72d_done = true;
						if (dmode == 2)
						{
							i72_host_tail(Fsum_obody, chk_img, chk_nomask);
							i72g::compareTail((const double *)MULTIDIM_ARRAY(chk_img), (const double *)MULTIDIM_ARRAY(op.Fimg.at(img_id)),
							                  (const double *)MULTIDIM_ARRAY(chk_nomask), (const double *)MULTIDIM_ARRAY(op.Fimg_nomask.at(img_id)),
							                  (size_t)2 * Y * X);
						}
					}
					else
					{
						d.cpToHost();
						d.streamSync();
					}
					i72g::countDev(i72d_done);
				}
				i72g::count(ok);
			}
#endif

			for (int obody = 0; (!i72g_done || i72g_mode >= 2) && obody < baseMLO->mymodel.nr_bodies; obody++)
			{
				if (obody != ibody) // Only subtract if other body is not this body....
				{
					// Get the right metadata
					int ocol_rot  = 0 + METADATA_LINE_LENGTH_BEFORE_BODIES + (obody) * METADATA_NR_BODY_PARAMS;
					int ocol_tilt = 1 + METADATA_LINE_LENGTH_BEFORE_BODIES + (obody) * METADATA_NR_BODY_PARAMS;
					int ocol_psi  = 2 + METADATA_LINE_LENGTH_BEFORE_BODIES + (obody) * METADATA_NR_BODY_PARAMS;
					int ocol_xoff = 3 + METADATA_LINE_LENGTH_BEFORE_BODIES + (obody) * METADATA_NR_BODY_PARAMS;
					int ocol_yoff = 4 + METADATA_LINE_LENGTH_BEFORE_BODIES + (obody) * METADATA_NR_BODY_PARAMS;
					int ocol_zoff = 5 + METADATA_LINE_LENGTH_BEFORE_BODIES + (obody) * METADATA_NR_BODY_PARAMS;
					//int ocol_norm = 6 + METADATA_LINE_LENGTH_BEFORE_BODIES + (obody) * METADATA_NR_BODY_PARAMS;

					Matrix2D<RFLOAT> Aresi,  Abody;
					// Aresi is the residual orientation for this obody
					Euler_angles2matrix(DIRECT_A2D_ELEM(baseMLO->exp_metadata, op.metadata_offset, ocol_rot),
										DIRECT_A2D_ELEM(baseMLO->exp_metadata, op.metadata_offset, ocol_tilt),
										DIRECT_A2D_ELEM(baseMLO->exp_metadata, op.metadata_offset, ocol_psi), Aresi, false);
					// The real orientation to be applied is the obody transformation applied and the original one
					Abody = Aori * (baseMLO->mymodel.orient_bodies[obody]).transpose() * baseMLO->A_rot90 * Aresi * baseMLO->mymodel.orient_bodies[obody];

					// Apply anisotropic mag and scaling
                    if (op.is_tomo) Abody = baseMLO->mydata.getRotationMatrix(part_id, img_id) * Abody;
					Abody = baseMLO->mydata.obsModel.applyAnisoMag(Abody, optics_group);
					Abody = baseMLO->mydata.obsModel.applyScaleDifference(Abody, optics_group, baseMLO->mymodel.ori_size, baseMLO->mymodel.pixel_size);

                    // TODO! The translation below will now work for 2D stacks in 2D, just like selfTranslate() didn't work upwards; Also need to apply per-image rotations, Aproj!
                    if (op.is_tomo) REPORT_ERROR("ERROR: multibody for STA not implemented yet!");

					// Get the FT of the projection in the right direction
					MultidimArray<Complex> FTo;
					FTo.initZeros(Fimg);
					// The following line gets the correct pointer to account for overlap in the bodies
					int oobody = DIRECT_A2D_ELEM(baseMLO->mymodel.pointer_body_overlap, ibody, obody);
					baseMLO->mymodel.PPref[oobody].get2DFourierTransform(FTo, Abody);
#if defined(_CUDA_ENABLED) && !defined(PROJECTOR_NO_TEXTURES)
					if (i72g_done && i72g_mode == 3)
						i72g::debugOne(i72g_B.b[i72g_k], YSIZE(FTo), XSIZE(FTo), (const double *)MULTIDIM_ARRAY(FTo), accMLO->prepStream);
					i72g_k++;
#endif

					/********************************************************************************
					 * Currently CPU-memory for projectors is not deallocated when doing multibody
					 * due to the previous line. See cpu_ml_optimiser.cpp, cuda_ml_optimiser.cu and
					 * hip_ml_optimiser.hip.cpp
					 ********************************************************************************/

					// 17May2017: Body is centered at its own COM
					// move it back to its place in the original particle image
                    int shiftdim = (accMLO->shiftsIs3D) ? 3 : 2 ;
                    Matrix1D<RFLOAT> other_projected_com(shiftdim);

					// Projected COM for this body (using Aori, just like above for ibody and my_projected_com!!!)
					other_projected_com = Aori * (baseMLO->mymodel.com_bodies[obody]);
					// This will have made other_projected_com of size 3 again! resize to shiftdim
                    other_projected_com.resize(shiftdim);

					// Do the exact same as was done for the ibody, but DONT selfROUND here, as later phaseShift applied to ibody below!!!
					other_projected_com -= my_old_offset_ori;

					// Subtract refined obody-displacement
					XX(other_projected_com) -= DIRECT_A2D_ELEM(baseMLO->exp_metadata, op.metadata_offset, ocol_xoff);
					YY(other_projected_com) -= DIRECT_A2D_ELEM(baseMLO->exp_metadata, op.metadata_offset, ocol_yoff);
					if (accMLO->shiftsIs3D)
						ZZ(other_projected_com) -= DIRECT_A2D_ELEM(baseMLO->exp_metadata, op.metadata_offset, ocol_zoff);

					// Add the my_old_offset=selfRound(my_old_offset_ori - my_projected_com) already applied to this image for ibody
					other_projected_com += my_old_offset;

					shiftImageInFourierTransform(FTo, Faux, (RFLOAT)baseMLO->image_full_size[optics_group],
							XX(other_projected_com), YY(other_projected_com),
                            (accMLO->shiftsIs3D) ? ZZ(other_projected_com) : 0.);

					// Sum the Fourier transforms of all the obodies
					Fsum_obody += Faux;

				} // end if obody != ibody
			} // end for obody
#if defined(_CUDA_ENABLED) && !defined(PROJECTOR_NO_TEXTURES)
			if (i72g_done && i72g_mode >= 2)
			{
				// mode 2: compare with the host sum just built, then continue with the GPU sum (outputs equal mode 1)
				i72g::compare((const double *)MULTIDIM_ARRAY(Fsum_obody), (const double *)MULTIDIM_ARRAY(i72g_gpu),
				              MULTIDIM_SIZE(Fsum_obody));
				Fsum_obody = i72g_gpu;
			}
#endif

			if (!i72d_done)
				i72_host_tail(Fsum_obody, op.Fimg.at(img_id), op.Fimg_nomask.at(img_id));
		} // end if mymodel.nr_bodies > 1


	} // end loop img_id
	//accMLO->transformer.clear();
#ifdef TIMING
	if (part_id == baseMLO->exp_my_first_part_id)
		baseMLO->timer.toc(baseMLO->TIMING_ESP_FT);
#endif
	delete _fts;
	GTOC(accMLO->timer,"getFourierTransformsAndCtfs");
	GATHERGPUTIMINGS(accMLO->timer);
}

// I56: run the image-preparation stage, on the instance's high-priority stream when RELION_PREP_PRIORITY=1
// (MlOptimiserCuda::prepStream != cudaStreamPerThread), else exactly the native call. Used by the per-particle
// path and by the A2 batched driver's stage A. Fenced on entry (the stage reuses transformer1/devScalars and
// allocator blocks this thread's earlier per-thread-stream work may still touch) and on exit (all later stages
// run on the per-thread stream and read its results; nothing created on prepStream escapes the stage).
template <class MlClass>
inline void getFourierTransformsAndCtfsStaged(long int part_id,
		OptimisationParamters &op,
		SamplingParameters &sp,
		MlOptimiser *baseMLO,
		MlClass *accMLO,
		AccPtrFactory ptrFactory,
		int ibody = 0)
{
#ifdef _CUDA_ENABLED
	if (accMLO->prepStream != cudaStreamPerThread)
	{
		HANDLE_ERROR(cudaStreamSynchronize(cudaStreamPerThread));
		AccPtrFactory prepFactory(accMLO->allocator, accMLO->prepStream);
		getFourierTransformsAndCtfs<MlClass>(part_id, op, sp, baseMLO, accMLO, prepFactory, ibody);
		HANDLE_ERROR(cudaStreamSynchronize(accMLO->prepStream));
		return;
	}
#endif
	getFourierTransformsAndCtfs<MlClass>(part_id, op, sp, baseMLO, accMLO, ptrFactory, ibody);
}

// ----------------------------------------------------------------------------
// ------------------ getAllSquaredDifferencesCoarse --------------------------
// ----------------------------------------------------------------------------
// I95: --skip_align on the accelerated path. The sampling object then holds one orientation and one translation per
// particle (MlOptimiser::expectationSomeParticles), and sp.itrans_min / sp.idir_min / sp.ipsi_min are this particle's
// index into them, while the kernels' arrays are per particle (relative indices from 0). Sampling lookups must add the
// base; for every other mode the base is 0, so nothing changes there.
// I95 debug: RELION_I95_DEBUG=N prints the pass results of the first N particles of each rank (stderr)
inline bool i95Debug(const MlOptimiser *baseMLO, const OptimisationParamters &op)
{
	static const long n = [] { const char *e = getenv("RELION_I95_DEBUG"); return (e != NULL && *e) ? atol(e) : 0L; }();
	static std::atomic<long> calls(0);
	return n > 0 && calls++ < 2 * n;
}
inline long int i95TransBase(const MlOptimiser *baseMLO, const SamplingParameters &sp)
{
	return baseMLO->do_skip_align ? (long int)sp.itrans_min : 0L;
}
inline long int i95DirBase(const MlOptimiser *baseMLO, const SamplingParameters &sp)
{
	return (baseMLO->do_skip_align || baseMLO->do_skip_rotate) ? (long int)sp.idir_min : 0L;
}

template <class MlClass>
void getAllSquaredDifferencesCoarse(
		unsigned exp_ipass,
		OptimisationParamters &op,
		SamplingParameters &sp,
		MlOptimiser *baseMLO,
		MlClass *accMLO,
	 	AccPtr<XFLOAT> &Mweight,
	 	AccPtrFactory ptrFactory,
	 	int ibody = 0)
{

#ifdef TIMING
	if (op.part_id == baseMLO->exp_my_first_part_id)
		baseMLO->timer.tic(baseMLO->TIMING_ESP_DIFF1);
#endif

	CUSTOM_ALLOCATOR_REGION_NAME("DIFF_COARSE");

	CTIC(accMLO->timer,"diff_pre_gpu");

	std::vector<MultidimArray<Complex > > dummy;
	std::vector<std::vector<MultidimArray<Complex > > > dummy2;
	MultidimArray<RFLOAT> dummyRF;
	baseMLO->precalculateShiftedImagesCtfsAndInvSigma2s(false, false, op.part_id, sp.current_oversampling, op.metadata_offset, // inserted SHWS 12112015
			sp.itrans_min, sp.itrans_max, op.Fimg, dummy, op.Fctf, op.old_offset, dummy2, dummy2,
			op.local_Fctf, op.local_sqrtXi2, op.local_Minvsigma2, op.FstMulti, dummyRF);

	CTOC(accMLO->timer,"diff_pre_gpu");
#ifdef _SYCL_ENABLED
	deviceStream_t devAcc = accMLO->getSyclDevice();
#endif
#ifdef _HIP_ENABLED
    std::vector< AccProjectorPlan > projectorPlans(0, (HipCustomAllocator *)accMLO->getAllocator());
#else
    std::vector< AccProjectorPlan > projectorPlans(0, (CudaCustomAllocator *)accMLO->getAllocator());
#endif

    int optics_group = baseMLO->mydata.getOpticsGroup(op.part_id); // get optics group of first image for this particle...
    long int group_id = baseMLO->mydata.getGroupId(op.part_id);
    RFLOAT my_pixel_size = baseMLO->mydata.getImagePixelSize(op.part_id);

    //If particle specific sampling plan required
	if (accMLO->generateProjectionPlanOnTheFly)
	{
		CTIC(accMLO->timer,"generateProjectionSetupCoarse");
#ifdef _HIP_ENABLED
        projectorPlans.resize(baseMLO->mymodel.nr_classes * sp.nr_images, (HipCustomAllocator *)accMLO->getAllocator());
#else
        projectorPlans.resize(baseMLO->mymodel.nr_classes * sp.nr_images, (CudaCustomAllocator *)accMLO->getAllocator());
#endif

		for (unsigned long iclass = sp.iclass_min; iclass <= sp.iclass_max; iclass++)
		{
			if (baseMLO->mymodel.pdf_class[iclass] > 0.)
			{

                for (unsigned long img_id = 0; img_id < sp.nr_images; img_id++)
		        {

                    Matrix2D<RFLOAT> MBL, MBR, Aori;

                    if (baseMLO->mymodel.nr_bodies > 1)
                    {
                        RFLOAT rot_ori = DIRECT_A2D_ELEM(baseMLO->exp_metadata, op.metadata_offset, METADATA_ROT);
                        RFLOAT tilt_ori = DIRECT_A2D_ELEM(baseMLO->exp_metadata, op.metadata_offset, METADATA_TILT);
                        RFLOAT psi_ori = DIRECT_A2D_ELEM(baseMLO->exp_metadata, op.metadata_offset, METADATA_PSI);
                        Euler_angles2matrix(rot_ori, tilt_ori, psi_ori, Aori, false);

                        MBL = Aori * (baseMLO->mymodel.orient_bodies[ibody]).transpose() * baseMLO->A_rot90;
                        MBR = baseMLO->mymodel.orient_bodies[ibody];
                    }

                    Matrix2D<RFLOAT> mag;
                    if (op.is_tomo)
                    {
                        mag = baseMLO->mydata.getRotationMatrix(op.part_id, img_id);
                    }
                    else
                    {
                        mag.initIdentity(3);
                    }

                    mag = baseMLO->mydata.obsModel.applyAnisoMag(mag, optics_group);
                    mag = baseMLO->mydata.obsModel.applyScaleDifference(mag, optics_group, baseMLO->mymodel.ori_size, baseMLO->mymodel.pixel_size);
                    if (!mag.isIdentity())
                    {
                        if (MBL.mdimx == 3 && MBL.mdimx ==3) MBL = mag * MBL;
                        else MBL = mag;
                    }

#ifdef _SYCL_ENABLED
					projectorPlans[iclass*sp.nr_images + img_id].setSyclDevice(devAcc);
#endif
                    projectorPlans[iclass*sp.nr_images + img_id].setup(
                            baseMLO->sampling,
                            op.directions_prior,
                            op.psi_prior,
                            op.pointer_dir_nonzeroprior,
                            op.pointer_psi_nonzeroprior,
                            NULL, //Mcoarse_significant
                            baseMLO->mymodel.pdf_class,
                            baseMLO->mymodel.pdf_direction,
                            sp.nr_dir,
                            sp.nr_psi,
                            sp.idir_min,
                            sp.idir_max,
                            sp.ipsi_min,
                            sp.ipsi_max,
                            sp.itrans_min,
                            sp.itrans_max,
                            0, //current_oversampling
                            1, //nr_oversampled_rot
                            iclass,
                            true, //coarse
                            !IS_NOT_INV,
                            baseMLO->do_skip_align,
                            baseMLO->do_skip_rotate,
                            baseMLO->mymodel.orientational_prior_mode,
                            MBL,
                            MBR
                            );
                }
			}
		}
		CTOC(accMLO->timer,"generateProjectionSetupCoarse");
	}
	else
        projectorPlans = accMLO->bundle->coarseProjectionPlans;

	// Loop only from sp.iclass_min to sp.iclass_max to deal with seed generation in first iteration
	size_t allWeights_size(0);
	for (int exp_iclass = sp.iclass_min; exp_iclass <= sp.iclass_max; exp_iclass++)
		allWeights_size += projectorPlans[exp_iclass*sp.nr_images + 0].orientation_num * sp.nr_trans*sp.nr_oversampled_trans;

	AccPtr<XFLOAT> allWeights = ptrFactory.make<XFLOAT>(allWeights_size);

#ifdef _SYCL_ENABLED
	allWeights.setStreamAccType(devAcc);
 #ifdef USE_ONEDPL
	allWeights.accAlloc();
 #else
	allWeights.allAlloc();
 #endif
#else
	allWeights.accAlloc();
#endif
	deviceInitValue<XFLOAT>(allWeights, 0);  // Make sure entire array initialized

    bool do_CC = (baseMLO->iter == 1 && baseMLO->do_firstiter_cc) || baseMLO->do_always_cc;
    long unsigned translation_num((sp.itrans_max - sp.itrans_min + 1) * sp.nr_oversampled_trans);

    unsigned long image_size = op.local_Minvsigma2.nzyxdim;

	// here we introduce offsets for the trans_ and img_ in an array as it is more efficient to
	// copy one big array to/from GPU rather than four small arrays
	size_t trans_x_offset = 0*(size_t)translation_num;
	size_t trans_y_offset = 1*(size_t)translation_num;
	size_t trans_z_offset = 2*(size_t)translation_num;
	size_t img_re_offset = 0*(size_t)image_size;
	size_t img_im_offset = 1*(size_t)image_size;

	AccPtr<XFLOAT> Fimg_ = ptrFactory.make<XFLOAT>((size_t)image_size*2);
	AccPtr<XFLOAT> trans_xyz = ptrFactory.make<XFLOAT>((size_t)translation_num*3);
	AccPtr<XFLOAT> corr_img = ptrFactory.make<XFLOAT>((size_t)image_size);

#ifdef _SYCL_ENABLED
	Fimg_.setStreamAccType(devAcc);
	trans_xyz.setStreamAccType(devAcc);
	corr_img.setStreamAccType(devAcc);
#endif
	Fimg_.allAlloc();
	trans_xyz.allAlloc();
	corr_img.allAlloc();

	// Scratch for the register-tiled coarse diff2 kernel (one slice per class, see d2c_tiled::run)
	XFLOAT *d2c_scratch_ptr = nullptr;
	size_t d2c_per_class = 0;
#ifdef _CUDA_ENABLED
	AccPtr<XFLOAT> d2c_scratch = ptrFactory.make<XFLOAT>((size_t)0);
	if (!do_CC && !accMLO->dataIs3D && d2c_tiled::impl() > 0)
	{
		d2c_per_class = d2c_tiled::scratchFloats(translation_num, image_size);
		d2c_scratch.deviceAlloc(d2c_per_class * (size_t)(sp.iclass_max - sp.iclass_min + 1));
		d2c_scratch_ptr = ~d2c_scratch;
	}
#endif

    for (unsigned long img_id = 0; img_id < sp.nr_images; img_id++)
	{

		/*====================================
				Generate Translations
		======================================*/

		CTIC(accMLO->timer,"translation_1");

		std::vector<RFLOAT> oversampled_translations_x, oversampled_translations_y, oversampled_translations_z;

		for (long int itrans = 0; itrans < translation_num; itrans++)
		{
			// I95: with --skip_align the sampling holds one translation per particle; sp.itrans_min is this particle's
			baseMLO->sampling.getTranslationsInPixel(itrans + i95TransBase(baseMLO, sp), 0, my_pixel_size, oversampled_translations_x,
					oversampled_translations_y, oversampled_translations_z,
					(baseMLO->do_helical_refine) && (! baseMLO->ignore_helical_symmetry));

			RFLOAT xshift = 0., yshift = 0., zshift = 0.;

			xshift = oversampled_translations_x[0];
			yshift = oversampled_translations_y[0];
			if (accMLO->shiftsIs3D)
				zshift = oversampled_translations_z[0];

            if (op.is_tomo)
            {
                // op.old_offset was not yet applied for subtomos!
                // For helices: op.old_offset is in HELICAL COORDS, not CART_COORDS!
                xshift += XX(op.old_offset);
                yshift += YY(op.old_offset);
                zshift += ZZ(op.old_offset);
            }

            if ( (baseMLO->do_helical_refine) && (! baseMLO->ignore_helical_symmetry) )
			{
				RFLOAT rot_deg = DIRECT_A2D_ELEM(baseMLO->exp_metadata, op.metadata_offset, METADATA_ROT);
				RFLOAT tilt_deg = DIRECT_A2D_ELEM(baseMLO->exp_metadata, op.metadata_offset, METADATA_TILT);
				RFLOAT psi_deg = DIRECT_A2D_ELEM(baseMLO->exp_metadata,op.metadata_offset, METADATA_PSI);
				transformCartesianAndHelicalCoords(xshift, yshift, zshift, xshift, yshift, zshift, rot_deg, tilt_deg, psi_deg,
                                                   (accMLO->shiftsIs3D) ? (3) : (2), HELICAL_TO_CART_COORDS);
			}

            if (op.is_tomo)
            {
                baseMLO->mydata.getTranslationInTiltSeries(op.part_id, img_id,
                                                           xshift, yshift, zshift,
                                                           xshift, yshift, zshift);
            }

			trans_xyz[trans_x_offset+itrans] = -2 * PI * xshift / (double)baseMLO->image_full_size[optics_group];
			trans_xyz[trans_y_offset+itrans] = -2 * PI * yshift / (double)baseMLO->image_full_size[optics_group];
			trans_xyz[trans_z_offset+itrans] = -2 * PI * zshift / (double)baseMLO->image_full_size[optics_group];
		}

		XFLOAT scale_correction = baseMLO->do_scale_correction ? baseMLO->mymodel.scale_correction[group_id] : 1;

		const int exp_current_image_size = baseMLO->expectationScoringBoxSize(optics_group, true);
#ifdef _CUDA_ENABLED
		// H7-S10: device-built Fimg_/corr_img when s10minv != NULL; host arrays only for the fallback or the check mode
		XFLOAT *s10minv = (img_id == 0) ? h7s10PassMinv(accMLO, op, ptrFactory, image_size, exp_current_image_size, optics_group) : NULL;
		const bool s10host = (s10minv == NULL) || h7s10::checking();
		if (s10host)
			h7s10EnsureHost(op);
#else
		const bool s10host = true;
#endif
		MultidimArray<Complex > Fimg;
		if (s10host)
			windowFourierTransform(op.Fimg[img_id], Fimg, exp_current_image_size);

		for (unsigned long i = 0; s10host && i < image_size; i ++)
		{
			XFLOAT pixel_correction = 1.0/scale_correction;
			if (baseMLO->do_ctf_correction && fabs(op.local_Fctf[img_id].data[i]) > 1e-8)
			{
				// if ctf[i]==0, pix_corr[i] becomes NaN.
				// However, corr_img[i]==0, so pix-diff in kernel==0.
				// This is ok since originally, pix-diff==Img.real^2 + Img.imag^2,
				// which is ori-indep, and we subtract min_diff form ALL orients.

				if (baseMLO->refs_are_ctf_corrected)
				{
					pixel_correction /= op.local_Fctf[img_id].data[i];
				}
			}
			Fimg_[img_re_offset+i] = Fimg.data[i].real * pixel_correction;
			Fimg_[img_im_offset+i] = Fimg.data[i].imag * pixel_correction;
		}

		trans_xyz.cpToDevice();

		CTOC(accMLO->timer,"translation_1");

		// To speed up calculation, several image-corrections are grouped into a single pixel-wise "filter", or image-correciton

		if (s10host)
		{
#ifdef _SYCL_ENABLED
		corr_img.setAccType(accCPU);
#endif
		buildCorrImage(baseMLO,op,corr_img,img_id,group_id);
#ifdef _SYCL_ENABLED
		corr_img.setAccType(accSYCL);
#endif
		}
#ifdef _CUDA_ENABLED
		if (s10minv != NULL)   // H7-S10: built on the device
			h7s10PassLaunch(baseMLO, accMLO, op, s10minv, Fimg_, corr_img, image_size, exp_current_image_size,
					group_id, scale_correction);
		else
#endif
		{
			Fimg_.cpToDevice();
			corr_img.cpToDevice();
		}

        // do_CC does not seem Xi2 in the input allWeights!
        if (!do_CC)
        {
            AccUtilities::add<XFLOAT>(
                BLOCK_SIZE,
                allWeights.getStream(),
                (XFLOAT*)~allWeights,
                (XFLOAT) (op.highres_Xi2_img[img_id] / 2.),
                allWeights.getSize()
            );
        }

	#ifdef _HIP_ENABLED
		for (int exp_iclass = sp.iclass_min; exp_iclass <= sp.iclass_max; exp_iclass++)
			DEBUG_HANDLE_ERROR(hipStreamSynchronize(accMLO->classStreams[exp_iclass]));
		DEBUG_HANDLE_ERROR(hipStreamSynchronize(hipStreamPerThread));
    #elif _CUDA_ENABLED
   		accMLO->forkToClassStreams(sp.iclass_min, sp.iclass_max);
	#elif _SYCL_ENABLED
		if (accMLO->useStream())
			for (int exp_iclass = sp.iclass_min; exp_iclass <= sp.iclass_max; exp_iclass++)
				(accMLO->classStreams[exp_iclass])->waitAll();
		devAcc->waitAll();
    #endif

		// I93-P1: active pixels of this pass (Minvsigma2 != 0) for the tiled coarse kernel; nullptr = stock pixel grid
		const unsigned *d2c_act = nullptr;
		int d2c_act_n = 0;
#ifdef _CUDA_ENABLED
		if (d2c_scratch_ptr != nullptr)
		{
			const i93act::List *al = i93act::coarseList(op.local_Minvsigma2.data, (size_t) image_size,
					(size_t) op.local_Minvsigma2.xdim);
			if (al != nullptr)
			{
				d2c_act = al->d;
				d2c_act_n = al->n;
			}
		}
#endif

		for (unsigned long iclass = sp.iclass_min, allWeights_pos=0; iclass <= sp.iclass_max; iclass++)
		{
			int iproj;
			if (baseMLO->mymodel.nr_bodies > 1) iproj = ibody;
			else                                iproj = iclass;

			if ( projectorPlans[iclass*sp.nr_images + img_id].orientation_num > 0 )
			{
				AccProjectorKernel projKernel = AccProjectorKernel::makeKernel(
						accMLO->bundle->projectors[iproj],
						op.local_Minvsigma2.xdim,
						op.local_Minvsigma2.ydim,
						op.local_Minvsigma2.zdim,
						op.local_Minvsigma2.xdim-1);

                runDiff2KernelCoarse(
						projKernel,
						&(~trans_xyz)[trans_x_offset], //~trans_x,
						&(~trans_xyz)[trans_y_offset], //~trans_y,
						&(~trans_xyz)[trans_z_offset], //~trans_z,
						~corr_img,
						&(~Fimg_)[img_re_offset], //~Fimg_real,
						&(~Fimg_)[img_im_offset], //~Fimg_imag,
						~projectorPlans[iclass*sp.nr_images + img_id].eulers,
						&(~allWeights)[allWeights_pos],
						(XFLOAT) op.local_sqrtXi2[img_id],
						projectorPlans[iclass*sp.nr_images + img_id].orientation_num,
						translation_num,
						image_size,
						accMLO->classStreams[iclass],
						do_CC,
						accMLO->dataIs3D,
						d2c_scratch_ptr ? d2c_scratch_ptr + d2c_per_class * (size_t)(iclass - sp.iclass_min) : nullptr,
						d2c_act, d2c_act_n);
#if !defined(_SYCL_ENABLED) || defined(USE_ONEDPL)
				if (img_id == sp.nr_images - 1)
                    mapAllWeightsToMweights(
						~projectorPlans[iclass*sp.nr_images + img_id].iorientclasses,
						&(~allWeights)[allWeights_pos],
						&(~Mweight)[0],
						projectorPlans[iclass*sp.nr_images + img_id].orientation_num,
						translation_num,
						accMLO->classStreams[iclass]
						);
#endif
				/*====================================
				    	   Retrieve Results
				======================================*/
				allWeights_pos += projectorPlans[iclass*sp.nr_images + img_id].orientation_num*translation_num;
            }


		} // end loop iclass

	#ifdef _HIP_ENABLED
        for (unsigned long exp_iclass = sp.iclass_min; exp_iclass <= sp.iclass_max; exp_iclass++)
			DEBUG_HANDLE_ERROR(hipStreamSynchronize(accMLO->classStreams[exp_iclass]));
		DEBUG_HANDLE_ERROR(hipStreamSynchronize(hipStreamPerThread)); // does not appear to be NEEDED FOR NON-BLOCKING CLASS STREAMS in tests, but should be to sync against classStreams
    #elif _CUDA_ENABLED
		accMLO->joinFromClassStreams(sp.iclass_min, sp.iclass_max);
	#elif _SYCL_ENABLED
		if (accMLO->useStream())
			for (unsigned long exp_iclass = sp.iclass_min; exp_iclass <= sp.iclass_max; exp_iclass++)
				(accMLO->classStreams[exp_iclass])->waitAll();
	 #ifdef USE_ONEDPL
		devAcc->waitAll();
	 #else
		allWeights.cpToHost();
		allWeights.streamSync();

		for (unsigned long iclass = sp.iclass_min, allWeights_pos = 0; iclass <= sp.iclass_max; iclass++)
		{
			if ( projectorPlans[iclass*sp.nr_images + img_id].orientation_num > 0 && img_id == sp.nr_images - 1)
			{
				mapAllWeightsToMweights(
					~projectorPlans[iclass*sp.nr_images + img_id].iorientclasses,
					&allWeights[allWeights_pos],
					&(~Mweight)[0],
					projectorPlans[iclass*sp.nr_images + img_id].orientation_num,
					translation_num,
					accMLO->classStreams[iclass]
					);
				allWeights_pos += projectorPlans[iclass*sp.nr_images + img_id].orientation_num*translation_num;
			}
		}
	 #endif
	#endif

	} // end loop img_id

#if defined(_SYCL_ENABLED) && ! defined(USE_ONEDPL)
	allWeights.setAccType(accCPU);
#endif
#ifdef _CUDA_ENABLED
    AccUtilities::minToDevice<XFLOAT>(allWeights, &(accMLO->devScalars->min_c));
    cuda_kernel_set_min_diff2<<<1,1,0,cudaStreamPerThread>>>(&(accMLO->devScalars->min_c), &(accMLO->devScalars->min_diff2));
#else
    op.min_diff2 = AccUtilities::getMinOnDevice<XFLOAT>(allWeights);
#endif
    //std::cerr << " min_diff2 coarse= " << op.min_diff2 << std::endl;

#ifdef TIMING
	if (op.part_id == baseMLO->exp_my_first_part_id)
		baseMLO->timer.toc(baseMLO->TIMING_ESP_DIFF1);
#endif
}

// ----------------------------------------------------------------------------
// -------------------- getAllSquaredDifferencesFine --------------------------
// ----------------------------------------------------------------------------
template <class MlClass>
void getAllSquaredDifferencesFine(
		unsigned exp_ipass,
	OptimisationParamters &op,
	SamplingParameters &sp,
	MlOptimiser *baseMLO,
	MlClass *accMLO,
	IndexedDataArray &FinePassWeights,
	std::vector< IndexedDataArrayMask > &FPCMasks,
	ProjectionParams &FineProjectionData,
	AccPtrFactory ptrFactory,
	int ibody)
{
#ifdef TIMING
	if (op.part_id == baseMLO->exp_my_first_part_id)
		baseMLO->timer.tic(baseMLO->TIMING_ESP_DIFF2);
#endif

    // Make sure entire array initialized, as loop over img_id now sums to old value...
    deviceInitValue<XFLOAT>(FinePassWeights.weights, 0);

    CUSTOM_ALLOCATOR_REGION_NAME("DIFF_FINE");
	CTIC(accMLO->timer,"diff_pre_gpu");

	CTIC(accMLO->timer,"precalculateShiftedImagesCtfsAndInvSigma2s");
	std::vector<MultidimArray<Complex > > dummy;
	std::vector<std::vector<MultidimArray<Complex > > > dummy2;
	MultidimArray<RFLOAT> dummyRF;
	baseMLO->precalculateShiftedImagesCtfsAndInvSigma2s(false, false, op.part_id, sp.current_oversampling, op.metadata_offset, // inserted SHWS 12112015
			sp.itrans_min, sp.itrans_max, op.Fimg, dummy, op.Fctf, op.old_offset, dummy2, dummy2,
			op.local_Fctf, op.local_sqrtXi2, op.local_Minvsigma2, op.FstMulti, dummyRF);
	CTOC(accMLO->timer,"precalculateShiftedImagesCtfsAndInvSigma2s");


	CTOC(accMLO->timer,"diff_pre_gpu");

#ifdef _SYCL_ENABLED
	deviceStream_t devAcc = accMLO->getSyclDevice();
#endif
	/*=======================================================================================
										  Particle Iteration
	=========================================================================================*/
    unsigned long newDataSize(0);

    long int group_id = baseMLO->mydata.getGroupId(op.part_id);
    RFLOAT my_pixel_size = baseMLO->mydata.getImagePixelSize(op.part_id);
    int optics_group = baseMLO->mydata.getOpticsGroup(op.part_id);
    unsigned long image_size = op.local_Minvsigma2.nzyxdim;
	long unsigned translation_num((sp.itrans_max - sp.itrans_min + 1) * sp.nr_oversampled_trans);
	// here we introduce offsets for the trans_ and img_ in an array as it is more efficient to
	// copy one big array to/from GPU rather than four small arrays
	size_t trans_x_offset = 0*(size_t)translation_num;
	size_t trans_y_offset = 1*(size_t)translation_num;
	size_t trans_z_offset = 2*(size_t)translation_num;
	size_t img_re_offset = 0*(size_t)image_size;
	size_t img_im_offset = 1*(size_t)image_size;

	AccPtr<XFLOAT> Fimg_     = ptrFactory.make<XFLOAT>((size_t)image_size*2);
	AccPtr<XFLOAT> trans_xyz = ptrFactory.make<XFLOAT>((size_t)translation_num*3);
	AccPtr<XFLOAT> corr_img = ptrFactory.make<XFLOAT>((size_t)image_size);

#ifdef _SYCL_ENABLED
	Fimg_.setStreamAccType(devAcc);
	trans_xyz.setStreamAccType(devAcc);
	corr_img.setStreamAccType(devAcc);
#endif
	Fimg_.allAlloc();
	trans_xyz.allAlloc();
	corr_img.allAlloc();

    for (unsigned long img_id = 0; img_id < sp.nr_images; img_id++)
	{

		// Reset size without de-allocating: we will append everything significant within
		// the current allocation and then re-allocate the then determined (smaller) volume


		MultidimArray<Complex > Fref;
		Fref.resize(op.local_Minvsigma2);

		/*====================================
				Generate Translations
		======================================*/

		CTIC(accMLO->timer,"translation_2");

		std::vector<RFLOAT> oversampled_translations_x, oversampled_translations_y, oversampled_translations_z;

		int j = 0;
		for (long int itrans = 0; itrans < (sp.itrans_max - sp.itrans_min + 1); itrans++)
		{
			baseMLO->sampling.getTranslationsInPixel(itrans + i95TransBase(baseMLO, sp), baseMLO->adaptive_oversampling, my_pixel_size, oversampled_translations_x,
					oversampled_translations_y, oversampled_translations_z,
					(baseMLO->do_helical_refine) && (! baseMLO->ignore_helical_symmetry));

			for (long int iover_trans = 0; iover_trans < oversampled_translations_x.size(); iover_trans++)
			{
				RFLOAT xshift = 0., yshift = 0., zshift = 0.;

				xshift = oversampled_translations_x[iover_trans];
				yshift = oversampled_translations_y[iover_trans];
				if (accMLO->shiftsIs3D)
					zshift = oversampled_translations_z[iover_trans];

                if (op.is_tomo)
                {
                    // op.old_offset was not yet applied for subtomos!
                    // For helices: op.old_offset is in HELICAL COORDS, not CART_COORDS!
                    xshift += XX(op.old_offset);
                    yshift += YY(op.old_offset);
                    zshift += ZZ(op.old_offset);
                }

                if ( (baseMLO->do_helical_refine) && (! baseMLO->ignore_helical_symmetry) )
				{
                    RFLOAT rot_deg = DIRECT_A2D_ELEM(baseMLO->exp_metadata, op.metadata_offset, METADATA_ROT);
					RFLOAT tilt_deg = DIRECT_A2D_ELEM(baseMLO->exp_metadata, op.metadata_offset, METADATA_TILT);
					RFLOAT psi_deg = DIRECT_A2D_ELEM(baseMLO->exp_metadata, op.metadata_offset, METADATA_PSI);
					transformCartesianAndHelicalCoords(xshift, yshift, zshift, xshift, yshift, zshift, rot_deg, tilt_deg, psi_deg,
                                                       (accMLO->shiftsIs3D) ? (3) : (2), HELICAL_TO_CART_COORDS);
				}

                if (op.is_tomo)
                {
                    baseMLO->mydata.getTranslationInTiltSeries(op.part_id, img_id,
                                                               xshift, yshift, zshift,
                                                               xshift, yshift, zshift);
                }

				trans_xyz[trans_x_offset+j] = -2 * PI * xshift / (double)baseMLO->image_full_size[optics_group];
				trans_xyz[trans_y_offset+j] = -2 * PI * yshift / (double)baseMLO->image_full_size[optics_group];
				trans_xyz[trans_z_offset+j] = -2 * PI * zshift / (double)baseMLO->image_full_size[optics_group];
				j ++;
			}
		}

		XFLOAT scale_correction = baseMLO->do_scale_correction ? baseMLO->mymodel.scale_correction[group_id] : 1;

		const int exp_current_image_size = baseMLO->expectationScoringBoxSize(optics_group, false);
#ifdef _CUDA_ENABLED
		// H7-S10: device-built Fimg_/corr_img when s10minv != NULL; host arrays only for the fallback or the check mode
		XFLOAT *s10minv = (img_id == 0) ? h7s10PassMinv(accMLO, op, ptrFactory, image_size, exp_current_image_size, optics_group) : NULL;
		const bool s10host = (s10minv == NULL) || h7s10::checking();
		if (s10host)
			h7s10EnsureHost(op);
#else
		const bool s10host = true;
#endif
		MultidimArray<Complex > Fimg, Fimg_nomask;
		if (s10host)
			windowFourierTransform(op.Fimg[img_id], Fimg, exp_current_image_size);

		for (unsigned long i = 0; s10host && i < image_size; i ++)
		{
			XFLOAT pixel_correction = 1.0/scale_correction;
			if (baseMLO->do_ctf_correction && fabs(op.local_Fctf[img_id].data[i]) > 1e-8)
			{
				// if ctf[i]==0, pix_corr[i] becomes NaN.
				// However, corr_img[i]==0, so pix-diff in kernel==0.
				// This is ok since originally, pix-diff==Img.real^2 + Img.imag^2,
				// which is ori-indep, and we subtract min_diff form ALL orients.

				if (baseMLO->refs_are_ctf_corrected)
				{
					pixel_correction /= op.local_Fctf[img_id].data[i];
				}
			}

			Fimg_[img_re_offset+i] = Fimg.data[i].real * pixel_correction;
			Fimg_[img_im_offset+i] = Fimg.data[i].imag * pixel_correction;
		}

		CTOC(accMLO->timer,"translation_2");


		CTIC(accMLO->timer,"kernel_init_1");

		if (s10host)
		{
#ifdef _SYCL_ENABLED
		corr_img.setAccType(accCPU);
#endif
		buildCorrImage(baseMLO,op,corr_img,img_id,group_id);
#ifdef _SYCL_ENABLED
		corr_img.setAccType(accSYCL);
#endif
		}

		trans_xyz.cpToDevice();

#ifdef _CUDA_ENABLED
		if (s10minv != NULL)   // H7-S10: built on the device
			h7s10PassLaunch(baseMLO, accMLO, op, s10minv, Fimg_, corr_img, image_size, exp_current_image_size,
					group_id, scale_correction);
		else
#endif
		{
			Fimg_.cpToDevice();
			corr_img.cpToDevice();
		}

		// FD1: translated images for the fine pass, once per particle image (RELION_FD1=0 = per-job translation)
#ifdef _CUDA_ENABLED
		static const bool fd1 = !(std::getenv("RELION_FD1") != nullptr && std::getenv("RELION_FD1")[0] == '0');
		const bool use_fd1 = fd1 && accMLO->refIs3D && !accMLO->dataIs3D &&
				!((baseMLO->iter == 1 && baseMLO->do_firstiter_cc) || baseMLO->do_always_cc);
		AccPtr<XFLOAT> shifted = ptrFactory.make<XFLOAT>(use_fd1 ? (size_t)translation_num * image_size * 2 : (size_t)0);
		// H13-S4: shift only the candidate translations (children of significant coarse ones), launched once the fine
		// pass weights are known (below); RELION_H13_SHIFTLIST=0 shifts all translations here as before.
		static const bool h13_shiftlist = !(std::getenv("RELION_H13_SHIFTLIST") != nullptr && std::getenv("RELION_H13_SHIFTLIST")[0] == '0');
		const bool use_shiftlist = use_fd1 && h13_shiftlist && translation_num <= H13_SHIFT_LIST_MAX;
		if (use_fd1)
			shifted.deviceAlloc();
		if (use_fd1 && !use_shiftlist)
		{
			dim3 sgrid((image_size + 127) / 128, translation_num);
			cuda_kernel_shift_images_2d<<<sgrid, 128, 0, cudaStreamPerThread>>>(
				&(~Fimg_)[img_re_offset], &(~Fimg_)[img_im_offset],
				&(~trans_xyz)[trans_x_offset], &(~trans_xyz)[trans_y_offset],
				~shifted, (unsigned)image_size, (unsigned)translation_num,
				(int)op.local_Minvsigma2.xdim, (int)op.local_Minvsigma2.ydim, (int)op.local_Minvsigma2.xdim - 1);
			LAUNCH_HANDLE_ERROR(cudaGetLastError());
		}
		// H13-FD3: grouped fine diff2 jobs for the FD1 kernel: all candidate translations of an orientation in one job
		// (up to fd3_chunk) instead of runs of <= 4 contiguous ones, so each projection serves more translations.
		// RELION_H13_FD3: unset/1 = on, 0 = off, 2 = check (the run-based jobs and the FD1 kernel also run on a copy of
		// the scores and every score is compared bitwise; abort on any difference). RELION_H13_FD3_CHUNK = 16 or 32.
		static const int fd3_mode = [] { const char *e = std::getenv("RELION_H13_FD3"); return (e && *e) ? atoi(e) : 1; }();
		static const int fd3_chunk_env = [] { const char *e = std::getenv("RELION_H13_FD3_CHUNK"); return (e && *e) ? atoi(e) : 16; }();
		const bool use_fd3 = use_fd1 && fd3_mode != 0;
		const int fd3_chunk = use_fd3 ? (fd3_chunk_env > 16 ? 32 : 16) : 0;
		const size_t n_cls = (size_t)(sp.iclass_max - sp.iclass_min + 1);
		std::vector< AccPtr<size_t> > fd3_ref_origin(use_fd3 && fd3_mode == 2 ? n_cls : 0, ptrFactory.make<size_t>());
		std::vector< AccPtr<size_t> > fd3_ref_extent(use_fd3 && fd3_mode == 2 ? n_cls : 0, ptrFactory.make<size_t>());
		std::vector< AccPtr<XFLOAT> > fd3_ref_w(use_fd3 && fd3_mode == 2 ? n_cls : 0, ptrFactory.make<XFLOAT>());
#else
		const bool use_fd3 = false;
		const int fd3_chunk = 0, fd3_mode = 0;
#endif

		CTOC(accMLO->timer,"kernel_init_1");

		std::vector< AccPtr<XFLOAT> > eulers((size_t)(sp.iclass_max-sp.iclass_min+1), ptrFactory.make<XFLOAT>());

		AccPtrBundle AllEulers = ptrFactory.makeBundle();
#ifdef _SYCL_ENABLED
		AllEulers.setStreamAccType(devAcc);
#endif
		AllEulers.setSize(9*FineProjectionData.orientationNumAllClasses*sizeof(XFLOAT));
		AllEulers.allAlloc();

		newDataSize = 0;

		for (unsigned long exp_iclass = sp.iclass_min; exp_iclass <= sp.iclass_max; exp_iclass++)
		{
			FPCMasks[exp_iclass].weightNum=0;

			if ((baseMLO->mymodel.pdf_class[exp_iclass] > 0.) && (FineProjectionData.class_entries[exp_iclass] > 0) )
			{
                // use "slice" constructor with class-specific parameters to retrieve a temporary ProjectionParams with data for this class
                ProjectionParams thisClassProjectionData(	FineProjectionData,
                                                            FineProjectionData.class_idx[exp_iclass],
                                                            FineProjectionData.class_idx[exp_iclass]+FineProjectionData.class_entries[exp_iclass]);
                // since we retrieved the ProjectionParams for *the whole* class the orientation_num is also equal.

                thisClassProjectionData.orientation_num[0] = FineProjectionData.class_entries[exp_iclass];
                long unsigned orientation_num  = thisClassProjectionData.orientation_num[0];

               if(orientation_num==0)
                    continue;

                CTIC(accMLO->timer,"pair_list_1");
                long unsigned significant_num(0);
                long int nr_over_orient = baseMLO->sampling.oversamplingFactorOrientations(sp.current_oversampling);
                long int nr_over_trans = baseMLO->sampling.oversamplingFactorTranslations(sp.current_oversampling);
                // Prepare the mask of the weight-array for this class
                if (FPCMasks[exp_iclass].weightNum==0)
                    FPCMasks[exp_iclass].firstPos = newDataSize;


                int chunkSize(0);
                if(accMLO->dataIs3D)
                    chunkSize = D2F_CHUNK_DATA3D;
                else if(accMLO->refIs3D)
                    chunkSize = D2F_CHUNK_DATA3D;
                else
                    chunkSize = D2F_CHUNK_2D;
                const int refChunkSize = chunkSize;
                if (use_fd3)
                    chunkSize = fd3_chunk;

                auto &fine_mask = FPCMasks[exp_iclass];
                auto legacy_jobs = [&]() {
                    std::vector<unsigned long> over, parent;
                    for (long t = sp.itrans_min; t <= sp.itrans_max; ++t)
                        for (long child = 0; child < sp.nr_oversampled_trans; ++child)
                        {
                            parent.push_back(t - sp.itrans_min);
                            over.push_back(child);
                        }
                    return makeJobsForDiff2Fine(op, sp, orientation_num, translation_num,
                            thisClassProjectionData, over, parent, nr_over_orient, nr_over_trans,
                            FinePassWeights, fine_mask, chunkSize, use_fd3);
                };
#ifdef _CUDA_ENABLED
                // 0: legacy emitter; 1: bitmap emitter (default);
                // 2: compare every GPU-consumed index and job against baseline.
                static const int fine_jobs_mode = [] {
                    const char *e = std::getenv("RELION_I82_FINE_JOBS");
                    return (e && *e) ? std::atoi(e) : 1;
                }();
                const bool bitmap = fine_jobs_mode > 0 && baseMLO->mymodel.nr_bodies == 1 &&
                        !op.is_tomo && !accMLO->dataIs3D && sp.nr_dir > 0 && sp.nr_psi > 0 &&
                        sp.nr_trans > 0 && sp.nr_trans <= 64 &&
                        sp.nr_trans == sp.itrans_max - sp.itrans_min + 1 &&
                        sp.nr_oversampled_trans > 0 && chunkSize > 0 &&
                        translation_num == size_t(sp.nr_trans) * sp.nr_oversampled_trans;
                if (bitmap)
                {
                    auto run_bitmap = [&]() {
                        return makeJobsForDiff2FineRuns(op, sp, orientation_num, translation_num,
                                thisClassProjectionData, nr_over_orient, nr_over_trans,
                                FinePassWeights, fine_mask, chunkSize, use_fd3);
                    };
                    if (fine_jobs_mode == 2)
                    {
                        const size_t n = legacy_jobs(), j = fine_mask.jobNum, start = fine_mask.firstPos;
                        if (n == 0)
                        {
                            if (run_bitmap() != 0 || fine_mask.jobNum != j)
                                REPORT_ERROR("I82 changed the empty fine-job stream");
                        }
                        else
                        {
                            size_t *idx[] = {FinePassWeights.rot_id.getHostPtr() + start,
                                    FinePassWeights.rot_idx.getHostPtr() + start,
                                    FinePassWeights.trans_idx.getHostPtr() + start,
                                    FinePassWeights.ihidden_overs.getHostPtr() + start};
                            std::vector<size_t> expected[4];
                            for (int a = 0; a < 4; ++a) expected[a].assign(idx[a], idx[a] + n);
                            const std::vector<size_t> origin(fine_mask.jobOrigin.getHostPtr(), fine_mask.jobOrigin.getHostPtr() + j);
                            const std::vector<size_t> extent(fine_mask.jobExtent.getHostPtr(), fine_mask.jobExtent.getHostPtr() + j);
                            significant_num = run_bitmap();
                            if (significant_num != n || j != fine_mask.jobNum ||
                                !std::equal(origin.begin(), origin.end(), fine_mask.jobOrigin.getHostPtr()) ||
                                !std::equal(extent.begin(), extent.end(), fine_mask.jobExtent.getHostPtr()))
                                REPORT_ERROR("I82 changed the fine-job partition");
                            for (int a = 0; a < 4; ++a)
                                if (!std::equal(expected[a].begin(), expected[a].end(), idx[a]))
                                    REPORT_ERROR("I82 changed a fine-job index stream");
                            baseMLO->i82_fine_job_checks.fetch_add(1, std::memory_order_relaxed);
                        }
                    }
                    else
                        significant_num = run_bitmap();
                    if (significant_num && !baseMLO->i82_fine_jobs_used.load(std::memory_order_relaxed))
                        baseMLO->i82_fine_jobs_used.store(true, std::memory_order_relaxed);
                }
                else
#endif
                    significant_num = legacy_jobs();
#ifdef _CUDA_ENABLED
                if (use_fd3 && fd3_mode == 2 && significant_num > 0)
                {
                    // reference (upstream) job division: runs of contiguous translations of one orientation, <= refChunkSize
                    const size_t c = exp_iclass - sp.iclass_min, fp = FPCMasks[exp_iclass].firstPos;
                    std::vector<size_t> ro, rx;
                    size_t prev_r = 0, prev_t = 0; int tk = 0;
                    for (long int w = 0; w < significant_num; w++)
                    {
                        const size_t r = FinePassWeights.rot_idx[fp + w], t = FinePassWeights.trans_idx[fp + w];
                        if (w == 0 || r != prev_r || t != prev_t + 1 || tk >= refChunkSize)
                        {
                            ro.push_back((size_t)w); rx.push_back(0); tk = 0;
                        }
                        rx.back()++; tk++; prev_r = r; prev_t = t;
                    }
                    fd3_ref_origin[c].setSize(ro.size()); fd3_ref_origin[c].hostAlloc();
                    fd3_ref_extent[c].setSize(rx.size()); fd3_ref_extent[c].hostAlloc();
                    for (size_t k = 0; k < ro.size(); k++) { fd3_ref_origin[c][k] = ro[k]; fd3_ref_extent[c][k] = rx[k]; }
                    fd3_ref_origin[c].deviceAlloc(); fd3_ref_origin[c].cpToDevice();
                    fd3_ref_extent[c].deviceAlloc(); fd3_ref_extent[c].cpToDevice();
                }
#endif

                // extend size by number of significants found this class
                newDataSize += significant_num;

                FPCMasks[exp_iclass].weightNum = significant_num;
                FPCMasks[exp_iclass].lastPos = FPCMasks[exp_iclass].firstPos + significant_num;
                CTOC(accMLO->timer,"pair_list_1");

                CTIC(accMLO->timer,"IndexedArrayMemCp2");
                //bundleD2.pack(FPCMasks[exp_iclass].jobOrigin);
                //bundleD2.pack(FPCMasks[exp_iclass].jobExtent);

#ifdef _SYCL_ENABLED
				FPCMasks[exp_iclass].jobOrigin.setStreamAccType(devAcc);
				FPCMasks[exp_iclass].jobExtent.setStreamAccType(devAcc);
#endif
                FPCMasks[exp_iclass].jobOrigin.freeDeviceIfSet();
				FPCMasks[exp_iclass].jobExtent.freeDeviceIfSet();
				FPCMasks[exp_iclass].jobOrigin.deviceAlloc();
				FPCMasks[exp_iclass].jobExtent.deviceAlloc();
                FPCMasks[exp_iclass].jobOrigin.cpToDevice();
                FPCMasks[exp_iclass].jobExtent.cpToDevice();
                CTOC(accMLO->timer,"IndexedArrayMemCp2");

				Matrix2D<RFLOAT> MBL, MBR;

				if (baseMLO->mymodel.nr_bodies > 1)
				{
					Matrix2D<RFLOAT> Aori;
					RFLOAT rot_ori = DIRECT_A2D_ELEM(baseMLO->exp_metadata, op.metadata_offset, METADATA_ROT);
					RFLOAT tilt_ori = DIRECT_A2D_ELEM(baseMLO->exp_metadata, op.metadata_offset, METADATA_TILT);
					RFLOAT psi_ori = DIRECT_A2D_ELEM(baseMLO->exp_metadata, op.metadata_offset, METADATA_PSI);
					Euler_angles2matrix(rot_ori, tilt_ori, psi_ori, Aori, false);

					MBL = Aori * (baseMLO->mymodel.orient_bodies[ibody]).transpose() * baseMLO->A_rot90;
					MBR = baseMLO->mymodel.orient_bodies[ibody];
				}

				CTIC(accMLO->timer,"generateEulerMatrices");
				eulers[exp_iclass-sp.iclass_min].setSize(9*FineProjectionData.class_entries[exp_iclass]);
				eulers[exp_iclass-sp.iclass_min].hostAlloc();

				Matrix2D<RFLOAT> mag;
                if (op.is_tomo)
                {
                    mag = baseMLO->mydata.getRotationMatrix(op.part_id, img_id);
                }
                else
                {
                    mag.initIdentity(3);
                }

				mag = baseMLO->mydata.obsModel.applyAnisoMag(mag, optics_group);
				mag = baseMLO->mydata.obsModel.applyScaleDifference(mag, optics_group, baseMLO->mymodel.ori_size, baseMLO->mymodel.pixel_size);
				if (!mag.isIdentity())
				{
					if (MBL.mdimx == 3 && MBL.mdimx ==3) MBL = mag * MBL;
					else MBL = mag;
				}

				generateEulerMatrices(
						thisClassProjectionData,
						&(eulers[exp_iclass-sp.iclass_min])[0],
						true,
						MBL,
						MBR);

#ifdef _SYCL_ENABLED
				eulers[exp_iclass-sp.iclass_min].setStreamAccType(devAcc);
#endif
				AllEulers.pack(eulers[exp_iclass-sp.iclass_min]);

				CTOC(accMLO->timer,"generateEulerMatrices");
			}
		}

#ifdef _CUDA_ENABLED
		if (use_shiftlist)
		{
			// H13-S4: the translations referenced by any fine-pass candidate of this image (all classes)
			std::vector<char> need(translation_num, 0);
			for (unsigned long iclass = sp.iclass_min; iclass <= sp.iclass_max; iclass++)
			{
				const size_t fp = FPCMasks[iclass].firstPos, nw = FPCMasks[iclass].weightNum;
				for (size_t w = 0; w < nw; w++)
					need[FinePassWeights.trans_idx[fp + w]] = 1;
			}
			H13ShiftList sl; sl.n = 0;
			for (unsigned t = 0; t < translation_num; t++)
				if (need[t]) sl.t[sl.n++] = (unsigned short)t;
			if (sl.n > 0)
			{
				dim3 sgrid((image_size + 127) / 128, sl.n);
				cuda_kernel_shift_images_2d_list<<<sgrid, 128, 0, cudaStreamPerThread>>>(
					&(~Fimg_)[img_re_offset], &(~Fimg_)[img_im_offset],
					&(~trans_xyz)[trans_x_offset], &(~trans_xyz)[trans_y_offset],
					~shifted, (unsigned)image_size, sl,
					(int)op.local_Minvsigma2.xdim, (int)op.local_Minvsigma2.ydim, (int)op.local_Minvsigma2.xdim - 1);
				LAUNCH_HANDLE_ERROR(cudaGetLastError());
			}
		}
#endif
//		bundleD2.cpToDevice();
		AllEulers.cpToDevice();

		FinePassWeights.rot_id.cpToDevice(); //FIXME this is not used
		FinePassWeights.rot_idx.cpToDevice();
		FinePassWeights.trans_idx.cpToDevice();

	#ifdef _HIP_ENABLED
        for (unsigned long exp_iclass = sp.iclass_min; exp_iclass <= sp.iclass_max; exp_iclass++)
			DEBUG_HANDLE_ERROR(hipStreamSynchronize(accMLO->classStreams[exp_iclass]));
		DEBUG_HANDLE_ERROR(hipStreamSynchronize(hipStreamPerThread));
    #elif _CUDA_ENABLED
		accMLO->forkToClassStreams(sp.iclass_min, sp.iclass_max);
	#elif _SYCL_ENABLED
		if (accMLO->useStream())
			for (unsigned long exp_iclass = sp.iclass_min; exp_iclass <= sp.iclass_max; exp_iclass++)
				(accMLO->classStreams[exp_iclass])->waitAll();
        devAcc->waitAll();
	#endif

		for (unsigned long iclass = sp.iclass_min; iclass <= sp.iclass_max; iclass++)
		{
			int iproj;
			if (baseMLO->mymodel.nr_bodies > 1) iproj = ibody;
			else                                iproj = iclass;

			{
				long unsigned orientation_num  = FineProjectionData.class_entries[iclass];
				if(orientation_num==0)
					continue;

				long unsigned significant_num(FPCMasks[iclass].weightNum);
				if(significant_num==0)
					continue;

				CTIC(accMLO->timer,"Diff2MakeKernel");
				AccProjectorKernel projKernel = AccProjectorKernel::makeKernel(
						accMLO->bundle->projectors[iproj],
						op.local_Minvsigma2.xdim,
						op.local_Minvsigma2.ydim,
						op.local_Minvsigma2.zdim,
						op.local_Minvsigma2.xdim-1);
				CTOC(accMLO->timer,"Diff2MakeKernel");

				// Use the constructed mask to construct a partial class-specific input
				IndexedDataArray thisClassFinePassWeights(FinePassWeights,FPCMasks[iclass]);

#ifdef _CUDA_ENABLED
				if (use_fd3 && fd3_mode == 2)
				{
					// H13-FD3 check: snapshot the scores before the kernel adds to them
					const size_t c = iclass - sp.iclass_min;
					fd3_ref_w[c].setSize(significant_num);
					fd3_ref_w[c].deviceAlloc();
					DEBUG_HANDLE_ERROR(cudaMemcpyAsync(~fd3_ref_w[c], ~thisClassFinePassWeights.weights, significant_num * sizeof(XFLOAT),
							cudaMemcpyDeviceToDevice, accMLO->classStreams[iclass]));
				}
#endif

				CTIC(accMLO->timer,"Diff2CALL");

				runDiff2KernelFine(
						projKernel,
						~corr_img,
						&(~Fimg_)[img_re_offset], //~Fimg_real,
						&(~Fimg_)[img_im_offset], //~Fimg_imag,
						&(~trans_xyz)[trans_x_offset], //~trans_x,
						&(~trans_xyz)[trans_y_offset], //~trans_y,
						&(~trans_xyz)[trans_z_offset], //~trans_z,
						~eulers[iclass-sp.iclass_min],
						~thisClassFinePassWeights.rot_id,
						~thisClassFinePassWeights.rot_idx,
						~thisClassFinePassWeights.trans_idx,
						~FPCMasks[iclass].jobOrigin,
						~FPCMasks[iclass].jobExtent,
						~thisClassFinePassWeights.weights,
						op,
						baseMLO,
						orientation_num,
						translation_num,
						significant_num,
						image_size,
						img_id,
						iclass,
						accMLO->classStreams[iclass],
						FPCMasks[iclass].jobOrigin.getSize(),
						((baseMLO->iter == 1 && baseMLO->do_firstiter_cc) || baseMLO->do_always_cc),
						accMLO->dataIs3D
#ifdef _CUDA_ENABLED
						, use_fd1 ? ~shifted : (XFLOAT *)nullptr
						, fd3_chunk
#endif
						);
#ifdef _CUDA_ENABLED
				if (use_fd3 && fd3_mode == 2)
				{
					// H13-FD3 check: the reference kernel on the upstream job division, into the snapshot
					const size_t c = iclass - sp.iclass_min;
					cuda_kernel_diff2_fine_pre<D2F_BLOCK_SIZE_REF3D,D2F_CHUNK_REF3D><<<fd3_ref_origin[c].getSize(),D2F_BLOCK_SIZE_REF3D,0,accMLO->classStreams[iclass]>>>(
						~eulers[iclass-sp.iclass_min], ~shifted, projKernel, ~corr_img, ~fd3_ref_w[c], (unsigned)image_size,
						(XFLOAT)(op.highres_Xi2_img[img_id] / 2.), ~thisClassFinePassWeights.rot_idx, ~thisClassFinePassWeights.trans_idx,
						~fd3_ref_origin[c], ~fd3_ref_extent[c]);
					LAUNCH_HANDLE_ERROR(cudaGetLastError());
				}
#endif

//				#ifdef _CUDA_ENABLED
//				DEBUG_HANDLE_ERROR(cudaStreamSynchronize(cudaStreamPerThread));
//				#elif _HIP_ENABLED
//				DEBUG_HANDLE_ERROR(hipStreamSynchronize(hipStreamPerThread));
//				#endif
				CTOC(accMLO->timer,"Diff2CALL");

			} // end if class significant
#if defined(_SYCL_ENABLED) && !defined(USE_ONEDPL)
			FPCMasks[iclass].jobOrigin.freeDeviceIfSet();
			FPCMasks[iclass].jobOrigin.setAccType(accCPU);
			FPCMasks[iclass].jobExtent.freeDeviceIfSet();
			FPCMasks[iclass].jobExtent.setAccType(accCPU);
#endif
		} // end loop iclass

	#ifdef _HIP_ENABLED
        for (unsigned long exp_iclass = sp.iclass_min; exp_iclass <= sp.iclass_max; exp_iclass++)
			DEBUG_HANDLE_ERROR(hipStreamSynchronize(accMLO->classStreams[exp_iclass]));
		DEBUG_HANDLE_ERROR(hipStreamSynchronize(hipStreamPerThread));
    #elif _CUDA_ENABLED
		accMLO->joinFromClassStreams(sp.iclass_min, sp.iclass_max);
		if (use_fd3 && fd3_mode == 2)
		{
			// H13-FD3 check: every score of the grouped kernel must equal the reference bitwise
			DEBUG_HANDLE_ERROR(cudaStreamSynchronize(cudaStreamPerThread));
			static std::atomic<long> fd3_calls(0), fd3_scores(0);
			for (unsigned long iclass = sp.iclass_min; iclass <= sp.iclass_max; iclass++)
			{
				const size_t c = iclass - sp.iclass_min;
				const size_t n = FPCMasks[iclass].weightNum;
				if (n == 0 || fd3_ref_w[c].getSize() == 0)
					continue;
				std::vector<XFLOAT> a(n), b(n);
				DEBUG_HANDLE_ERROR(cudaMemcpy(a.data(), &(~FinePassWeights.weights)[FPCMasks[iclass].firstPos], n * sizeof(XFLOAT), cudaMemcpyDeviceToHost));
				DEBUG_HANDLE_ERROR(cudaMemcpy(b.data(), ~fd3_ref_w[c], n * sizeof(XFLOAT), cudaMemcpyDeviceToHost));
				for (size_t i = 0; i < n; i++)
					if (memcmp(&a[i], &b[i], sizeof(XFLOAT)) != 0)
					{
						fprintf(stderr, "FD3_CHECK MISMATCH part %ld class %lu score %zu of %zu: grouped %.9g reference %.9g (jobs %zu vs %zu)\n",
								(long)op.part_id, iclass, i, n, (double)a[i], (double)b[i], (size_t)FPCMasks[iclass].jobOrigin.getSize(), (size_t)fd3_ref_origin[c].getSize());
						REPORT_ERROR("H13-FD3 check: grouped fine diff2 differs from the reference");
					}
				const long nc = ++fd3_calls, ns = (fd3_scores += (long)n);
				if ((nc & (nc - 1)) == 0)
					fprintf(stderr, "FD3_CHECK ok %ld calls %ld scores (this call: %zu scores, jobs %zu grouped vs %zu reference)\n",
							nc, ns, n, (size_t)FPCMasks[iclass].jobOrigin.getSize(), (size_t)fd3_ref_origin[c].getSize());
			}
		}
	#elif _SYCL_ENABLED
		if (accMLO->useStream())
			for (unsigned long exp_iclass = sp.iclass_min; exp_iclass <= sp.iclass_max; exp_iclass++)
				(accMLO->classStreams[exp_iclass])->waitAll();
		devAcc->waitAll();
	 #ifndef USE_ONEDPL
		FinePassWeights.rot_id.freeDeviceIfSet();
		FinePassWeights.rot_id.setAccType(accCPU);

		FinePassWeights.rot_idx.freeDeviceIfSet();
		FinePassWeights.rot_idx.setAccType(accCPU);

		FinePassWeights.trans_idx.freeDeviceIfSet();
		FinePassWeights.trans_idx.setAccType(accCPU);

		FinePassWeights.weights.cpToHost();
		FinePassWeights.weights.streamSync();
		FinePassWeights.weights.freeDeviceIfSet();
		FinePassWeights.weights.setAccType(accCPU);
	 #endif
	#endif


	}// end loop img_id

    // This was moved outside the loop over img_id SHWS26Jul2022....
    FinePassWeights.setDataSize( newDataSize );

    CTIC(accMLO->timer,"collect_data_1");
    // SHWS6July2022: only search for smallest diff2 after all img_id have been summed
    // I95: also without oversampling for --skip_align - the fine kernel's diff2 can round below the coarse kernel's
    // minimum, and cuda_kernel_exponentiate_weights_fine zeroes every weight below min_diff2 (seen as zero weight sums)
    if(baseMLO->adaptive_oversampling!=0 || baseMLO->do_skip_align)
    {
#ifdef _CUDA_ENABLED
        AccUtilities::minToDevice<XFLOAT>(FinePassWeights.weights, &(accMLO->devScalars->min_c));
        cuda_kernel_set_min_diff2<<<1,1,0,cudaStreamPerThread>>>(&(accMLO->devScalars->min_c), &(accMLO->devScalars->min_diff2));
#else
        op.min_diff2 = (RFLOAT) AccUtilities::getMinOnDevice<XFLOAT>(FinePassWeights.weights);
#endif
    }
    CTOC(accMLO->timer,"collect_data_1");
    //std::cerr << "  fine pass minweight  =  " << op.min_diff2 << std::endl;

#ifdef TIMING
	if (op.part_id == baseMLO->exp_my_first_part_id)
		baseMLO->timer.toc(baseMLO->TIMING_ESP_DIFF2);
#endif
}

// ----------------------------------------------------------------------------
// -------------- convertAllSquaredDifferencesToWeights -----------------------
// ----------------------------------------------------------------------------
template<class MlClass>
void convertAllSquaredDifferencesToWeights(unsigned exp_ipass,
											OptimisationParamters &op,
											SamplingParameters &sp,
											MlOptimiser *baseMLO,
											MlClass *accMLO,
											IndexedDataArray &PassWeights,
											std::vector< IndexedDataArrayMask > &FPCMasks,
											AccPtr<XFLOAT> &Mweight, // FPCMasks = Fine-Pass Class-Masks
											AccPtrFactory ptrFactory,
											int ibody)
{
#ifdef TIMING
	if (op.part_id == baseMLO->exp_my_first_part_id)
	{
		if (exp_ipass == 0) baseMLO->timer.tic(baseMLO->TIMING_ESP_WEIGHT1);
		else baseMLO->timer.tic(baseMLO->TIMING_ESP_WEIGHT2);
	}
#endif

    RFLOAT my_sigma2_offset_x, my_sigma2_offset_y, my_sigma2_offset_z;
    if (baseMLO->offset_range_x > 0.) // after initialise() this implies also y/z ranges are > 0
    {
        my_sigma2_offset_x = (baseMLO->offset_range_x * baseMLO->offset_range_x) / 9.; // The search ranges are 3 sigma wide
        my_sigma2_offset_y = (baseMLO->offset_range_y * baseMLO->offset_range_y) / 9.; // The search ranges are 3 sigma wide
        my_sigma2_offset_z = (baseMLO->offset_range_z * baseMLO->offset_range_z) / 9.; // The search ranges are 3 sigma wide
    }
    else
    {
        my_sigma2_offset_x = my_sigma2_offset_y = my_sigma2_offset_z = (baseMLO->mymodel.nr_bodies > 1) ?
			baseMLO->mymodel.sigma_offset_bodies[ibody]*baseMLO->mymodel.sigma_offset_bodies[ibody] : baseMLO->mymodel.sigma2_offset;
    }

#if defined(_SYCL_ENABLED) && defined(USE_ONEDPL)
	deviceStream_t devAcc = accMLO->getSyclDevice();
#endif
	// Ready the "prior-containers" for all classes (remake every img_id)
	AccPtr<XFLOAT>  pdf_orientation       = ptrFactory.make<XFLOAT>((size_t)((sp.iclass_max-sp.iclass_min+1) * sp.nr_dir * sp.nr_psi));
	AccPtr<bool>    pdf_orientation_zeros = ptrFactory.make<bool>(pdf_orientation.getSize());
	AccPtr<XFLOAT>  pdf_offset            = ptrFactory.make<XFLOAT>((size_t)((sp.iclass_max-sp.iclass_min+1)*sp.nr_trans));
	AccPtr<bool>    pdf_offset_zeros      = ptrFactory.make<bool>(pdf_offset.getSize());

#if defined(_SYCL_ENABLED) && defined(USE_ONEDPL)
	pdf_orientation.setStreamAccType(devAcc);
	pdf_orientation_zeros.setStreamAccType(devAcc);

	pdf_orientation.allAlloc();
	pdf_orientation_zeros.allAlloc();

	pdf_offset.setStreamAccType(devAcc);
	pdf_offset_zeros.setStreamAccType(devAcc);
#else
	pdf_orientation.accAlloc();
	pdf_orientation_zeros.accAlloc();
#endif
	pdf_offset.allAlloc();
	pdf_offset_zeros.allAlloc();

	CUSTOM_ALLOCATOR_REGION_NAME("CASDTW_PDF");

	// pdf_orientation is img_id-independent, so we keep it above img_id scope
	CTIC(accMLO->timer,"get_orient_priors");
#ifdef _CUDA_ENABLED
	// A2 slice 2b-1: reuse the identical arrays of the previous particle/pass when the inputs are unchanged
	bool a2pc_done = false;
	if (A2PriorCache::enabled() && sizeof(XFLOAT) == sizeof(float) && sizeof(RFLOAT) == sizeof(double) &&
	    !(baseMLO->do_skip_align || baseMLO->do_skip_rotate) && baseMLO->mymodel.orientational_prior_mode == NOPRIOR)
	{
		A2PriorCache &pc = accMLO->priorCache;
		const unsigned long key[6] = {sp.iclass_min, sp.iclass_max, sp.idir_min, sp.idir_max, sp.ipsi_min, sp.ipsi_max};
		const size_t ndir = sp.idir_max - sp.idir_min + 1;
		bool same = pc.valid && memcmp(key, pc.key, sizeof(key)) == 0 && pc.n == pdf_orientation.getSize() &&
		            pc.pdfdir.size() == (sp.iclass_max - sp.iclass_min + 1) * ndir;
		for (unsigned long c = sp.iclass_min; same && c <= sp.iclass_max; c++)
			same = memcmp(&pc.pdfdir[(c - sp.iclass_min) * ndir],
			              &DIRECT_MULTIDIM_ELEM(baseMLO->mymodel.pdf_direction[c], sp.idir_min), ndir * sizeof(double)) == 0;
		if (!same)
		{
			// build with the unchanged production code into the per-particle buffers, then keep a device copy
			AccPtr<RFLOAT> pdfs = ptrFactory.make<RFLOAT>((size_t)((sp.iclass_max-sp.iclass_min+1) * sp.nr_dir * sp.nr_psi));
			pdfs.allAlloc();
			for (unsigned long exp_iclass = sp.iclass_min; exp_iclass <= sp.iclass_max; exp_iclass++)
				for (unsigned long idir = sp.idir_min, iorientclass = (exp_iclass-sp.iclass_min) * sp.nr_dir * sp.nr_psi; idir <=sp.idir_max; idir++)
					for (unsigned long ipsi = sp.ipsi_min; ipsi <= sp.ipsi_max; ipsi++, iorientclass++)
						pdfs[iorientclass] = DIRECT_MULTIDIM_ELEM(baseMLO->mymodel.pdf_direction[exp_iclass], idir);
			pdfs.cpToDevice();
			AccUtilities::initOrientations(pdfs, pdf_orientation, pdf_orientation_zeros);
			const size_t n = pdf_orientation.getSize();
			if (n > pc.cap)
			{
				pc.release();
				HANDLE_ERROR(cudaMalloc((void **)&pc.d_orient, n * sizeof(float)));
				HANDLE_ERROR(cudaMalloc((void **)&pc.d_zeros, n * sizeof(bool)));
				pc.cap = n;
			}
			HANDLE_ERROR(cudaMemcpyAsync(pc.d_orient, ~pdf_orientation, n * sizeof(float), cudaMemcpyDeviceToDevice, pdf_orientation.getStream()));
			HANDLE_ERROR(cudaMemcpyAsync(pc.d_zeros, ~pdf_orientation_zeros, n * sizeof(bool), cudaMemcpyDeviceToDevice, pdf_orientation.getStream()));
			memcpy(pc.key, key, sizeof(key));
			pc.n = n;
			pc.pdfdir.resize((sp.iclass_max - sp.iclass_min + 1) * ndir);
			for (unsigned long c = sp.iclass_min; c <= sp.iclass_max; c++)
				memcpy(&pc.pdfdir[(c - sp.iclass_min) * ndir],
				       &DIRECT_MULTIDIM_ELEM(baseMLO->mymodel.pdf_direction[c], sp.idir_min), ndir * sizeof(double));
			pc.valid = true;
			pc.builds++;
		}
		else
		{
			// same stream as every consumer (pdf_orientation's), so ordering against the previous particle is kept
			HANDLE_ERROR(cudaMemcpyAsync(~pdf_orientation, pc.d_orient, pc.n * sizeof(float), cudaMemcpyDeviceToDevice, pdf_orientation.getStream()));
			HANDLE_ERROR(cudaMemcpyAsync(~pdf_orientation_zeros, pc.d_zeros, pc.n * sizeof(bool), cudaMemcpyDeviceToDevice, pdf_orientation.getStream()));
			pc.hits++;
		}
		a2pc_done = true;
	}
	if (!a2pc_done)
	{
#endif
	AccPtr<RFLOAT> pdfs				= ptrFactory.make<RFLOAT>((size_t)((sp.iclass_max-sp.iclass_min+1) * sp.nr_dir * sp.nr_psi));
	pdfs.allAlloc();

	for (unsigned long exp_iclass = sp.iclass_min; exp_iclass <= sp.iclass_max; exp_iclass++)
		for (unsigned long idir = sp.idir_min, iorientclass = (exp_iclass-sp.iclass_min) * sp.nr_dir * sp.nr_psi; idir <=sp.idir_max; idir++)
			for (unsigned long ipsi = sp.ipsi_min; ipsi <= sp.ipsi_max; ipsi++, iorientclass++)
			{
				RFLOAT pdf(0);

				if (baseMLO->do_skip_align || baseMLO->do_skip_rotate)
					pdf = baseMLO->mymodel.pdf_class[exp_iclass];
				else if (baseMLO->mymodel.orientational_prior_mode == NOPRIOR)
					pdf = DIRECT_MULTIDIM_ELEM(baseMLO->mymodel.pdf_direction[exp_iclass], idir);
				else
					pdf = op.directions_prior[idir] * op.psi_prior[ipsi];

				pdfs[iorientclass] = pdf;
			}

	pdfs.cpToDevice();
	AccUtilities::initOrientations(pdfs, pdf_orientation, pdf_orientation_zeros);
#if defined(_SYCL_ENABLED) && defined(USE_ONEDPL)
	pdf_orientation.cpToDevice();
	pdf_orientation_zeros.cpToDevice();
#endif
#ifdef _CUDA_ENABLED
	}
#endif
	CTOC(accMLO->timer,"get_orient_priors");

	if(exp_ipass==0 || baseMLO->adaptive_oversampling!=0)
	{
		op.sum_weight = 1.; // initialised to one for firstiter_cc!
		op.max_weight = (RFLOAT)-1.;
	}

	if (exp_ipass==0)
		op.Mcoarse_significant.resizeNoCp(1,1,1, XSIZE(op.Mweight));

	XFLOAT my_significant_weight;
	op.significant_weight = 0.;

    RFLOAT my_pixel_size = baseMLO->mydata.getImagePixelSize(op.part_id);

    RFLOAT old_offset_x(0.), old_offset_y(0.), old_offset_z(0.);

    if (baseMLO->mymodel.nr_bodies > 1)
    {
        old_offset_x = old_offset_y = old_offset_z = 0.;
    }
    else
    {
        old_offset_x = XX(op.old_offset);
        old_offset_y = YY(op.old_offset);
        if (accMLO->shiftsIs3D)
            old_offset_z = ZZ(op.old_offset);
    }

    if ((baseMLO->iter == 1 && baseMLO->do_firstiter_cc) || baseMLO->do_always_cc)
    {
        if(exp_ipass==0)
        {
            int nr_coarse_weights = (sp.iclass_max-sp.iclass_min+1) * sp.nr_dir * sp.nr_psi * sp.nr_trans;
#if defined(_SYCL_ENABLED) && defined(USE_ONEDPL)
			PassWeights.weights.setStreamAccType(devAcc);
#endif
            PassWeights.weights.setAccPtr(&(~Mweight)[0]);
            PassWeights.weights.setHostPtr(&Mweight[0]);
            PassWeights.weights.setSize(nr_coarse_weights);
            PassWeights.weights.doFreeHost=false;
        }

        std::pair<size_t, XFLOAT> min_pair=AccUtilities::getArgMinOnDevice<XFLOAT>(PassWeights.weights);
        PassWeights.weights.cpToHost();
#ifdef _HIP_ENABLED
        DEBUG_HANDLE_ERROR(hipStreamSynchronize(hipStreamPerThread));
#else
        DEBUG_HANDLE_ERROR(cudaStreamSynchronize(cudaStreamPerThread));
#endif

        // This gives the non-reproducible results with oversampling==0 and do_firstiter_cc....
        //if (exp_ipass==0)
        //     for (int ihidden = 0; ihidden < XSIZE(op.Mcoarse_significant); ihidden++)
        //        std::cerr << ihidden << " " << PassWeights.weights[ihidden] <<" " << DIRECT_A1D_ELEM(op.Mweight, ihidden) << " best-idx= " << min_pair.first << " best= " << min_pair.second << std::endl;

        //Set all device-located weights to zero, and only the smallest one to 1.
#ifdef _CUDA_ENABLED
        DEBUG_HANDLE_ERROR(cudaMemsetAsync(~(PassWeights.weights), 0.f, PassWeights.weights.getSize()*sizeof(XFLOAT),0));

        XFLOAT unity=1;
        DEBUG_HANDLE_ERROR(cudaMemcpyAsync( &(PassWeights.weights(min_pair.first) ), &unity, sizeof(XFLOAT), cudaMemcpyHostToDevice, 0));

        PassWeights.weights.cpToHost();
        DEBUG_HANDLE_ERROR(cudaStreamSynchronize(cudaStreamPerThread));
#elif _HIP_ENABLED
        DEBUG_HANDLE_ERROR(hipMemsetAsync(~(PassWeights.weights), 0.f, PassWeights.weights.getSize()*sizeof(XFLOAT),0));

        XFLOAT unity=1;
        DEBUG_HANDLE_ERROR(hipMemcpyAsync( &(PassWeights.weights(min_pair.first) ), &unity, sizeof(XFLOAT), hipMemcpyHostToDevice, 0));

        PassWeights.weights.cpToHost();
        DEBUG_HANDLE_ERROR(hipStreamSynchronize(hipStreamPerThread));
#elif defined(_SYCL_ENABLED) && defined(USE_ONEDPL)
		deviceInitValue<XFLOAT>(PassWeights.weights, (XFLOAT)0.0);
		PassWeights.weights.setAccValueAt((XFLOAT)1.0, min_pair.first);
		PassWeights.weights.cpToHost();
		PassWeights.weights.streamSync();
#else
        deviceInitValue<XFLOAT>(PassWeights.weights, (XFLOAT)0.0);
        PassWeights.weights[min_pair.first] = (XFLOAT)1.0;
#endif


        my_significant_weight = 0.999;
        DIRECT_A2D_ELEM(baseMLO->exp_metadata, op.metadata_offset, METADATA_NR_SIGN) = (RFLOAT) 1.;
        if (exp_ipass==0) // TODO better memset, 0 => false , 1 => true
            for (int ihidden = 0; ihidden < XSIZE(op.Mcoarse_significant); ihidden++)
                if (DIRECT_A1D_ELEM(op.Mweight, ihidden) >= my_significant_weight)
                    DIRECT_A1D_ELEM(op.Mcoarse_significant, ihidden) = true;
                else
                    DIRECT_A1D_ELEM(op.Mcoarse_significant, ihidden) = false;
        else
        {
            std::pair<size_t, XFLOAT> max_pair = AccUtilities::getArgMaxOnDevice<XFLOAT>(PassWeights.weights);
            op.max_index.fineIdx = PassWeights.ihidden_overs[max_pair.first];
            op.max_weight = max_pair.second;
        }

    }
    else
    {


        long int sumRedSize=0;
        for (unsigned long exp_iclass = sp.iclass_min; exp_iclass <= sp.iclass_max; exp_iclass++)
            sumRedSize+= (exp_ipass==0) ? ceilf((float)(sp.nr_dir*sp.nr_psi)/(float)SUMW_BLOCK_SIZE) : ceil((float)FPCMasks[exp_iclass].jobNum / (float)SUMW_BLOCK_SIZE);

        // loop through making translational priors for all classes this img_id - then copy all at once - then loop through kernel calls ( TODO: group kernel calls into one big kernel)
        CTIC(accMLO->timer,"get_offset_priors");

        for (unsigned long exp_iclass = sp.iclass_min; exp_iclass <= sp.iclass_max; exp_iclass++)
        {
            RFLOAT myprior_x(0.), myprior_y(0.), myprior_z(0.);
            if (baseMLO->mymodel.nr_bodies > 1)
            {
                myprior_x = myprior_y = myprior_z = 0.;
            }
            else if (baseMLO->mymodel.ref_dim == 2 && !baseMLO->do_helical_refine)
            {
                myprior_x = XX(baseMLO->mymodel.prior_offset_class[exp_iclass]);
                myprior_y = YY(baseMLO->mymodel.prior_offset_class[exp_iclass]);
            }
            else
            {
                myprior_x = XX(op.prior);
                myprior_y = YY(op.prior);
                if (accMLO->shiftsIs3D)
                    myprior_z = ZZ(op.prior);
            }

            for (unsigned long itrans = sp.itrans_min; itrans <= sp.itrans_max; itrans++)
            {

                // If it is doing helical refinement AND Cartesian vector myprior has a length > 0, transform the vector to its helical coordinates
                if ( (baseMLO->do_helical_refine) && (! baseMLO->ignore_helical_symmetry))
                {
                    RFLOAT mypriors_len2 = myprior_x * myprior_x + myprior_y * myprior_y;
                    if (accMLO->shiftsIs3D)
                        mypriors_len2 += myprior_z * myprior_z;

                    if (mypriors_len2 > 0.00001)
                    {
                        RFLOAT rot_deg = DIRECT_A2D_ELEM(baseMLO->exp_metadata, op.metadata_offset, METADATA_ROT);
                        RFLOAT tilt_deg = DIRECT_A2D_ELEM(baseMLO->exp_metadata, op.metadata_offset, METADATA_TILT);
                        RFLOAT psi_deg = DIRECT_A2D_ELEM(baseMLO->exp_metadata, op.metadata_offset, METADATA_PSI);
                        transformCartesianAndHelicalCoords(myprior_x, myprior_y, myprior_z, myprior_x, myprior_y, myprior_z, rot_deg, tilt_deg, psi_deg,
                                                           (accMLO->shiftsIs3D) ? (3) : (2), CART_TO_HELICAL_COORDS);
                    }
                }
                // (For helical refinement) Now offset, old_offset, sampling.translations and myprior are all in helical coordinates

                // To speed things up, only calculate pdf_offset at the coarse sampling.
                // That should not matter much, and that way one does not need to calculate all the OversampledTranslations
                double pdf(0), pdf_zeros(0);
                RFLOAT offset_x = old_offset_x + baseMLO->sampling.translations_x[itrans];
                RFLOAT offset_y = old_offset_y + baseMLO->sampling.translations_y[itrans];
                double tdiff2 = 0.;

                if ( (! baseMLO->do_helical_refine) || (baseMLO->ignore_helical_symmetry) )
                    tdiff2 += (offset_x - myprior_x) * (offset_x - myprior_x) / (-2. * my_sigma2_offset_x);
                tdiff2 += (offset_y - myprior_y) * (offset_y - myprior_y) / (-2. * my_sigma2_offset_y);
                if (accMLO->shiftsIs3D)
                {
                    RFLOAT offset_z = old_offset_z + baseMLO->sampling.translations_z[itrans];
                    if ( (! baseMLO->do_helical_refine) || (baseMLO->ignore_helical_symmetry) )
                        tdiff2 += (offset_z - myprior_z) * (offset_z - myprior_z) / (-2. * my_sigma2_offset_z);
                }

                // As of version 3.1, sigma_offsets are in Angstroms!
                tdiff2 *= my_pixel_size * my_pixel_size;

                // P(offset|sigma2_offset)
                // This is the probability of the offset, given the model offset and variance.
                if (my_sigma2_offset_x < 0.0001)
                {
                    pdf_zeros = tdiff2 > 0.;
                    pdf = pdf_zeros ? 0. : 1.;

                }
                else
                {
                    pdf_zeros = false;
                    pdf = tdiff2;
                }

                // I95: itrans runs over sampling indices; the array is per (class, translation of this particle)
                pdf_offset_zeros[(exp_iclass-sp.iclass_min)*sp.nr_trans + itrans - sp.itrans_min] = pdf_zeros;
                pdf_offset     [(exp_iclass-sp.iclass_min)*sp.nr_trans + itrans - sp.itrans_min] = pdf;
            }
        }

        pdf_offset_zeros.cpToDevice();
        pdf_offset.cpToDevice();

        CTOC(accMLO->timer,"get_offset_priors");
        CTIC(accMLO->timer,"sumweight1");

        if(exp_ipass==0)
        {
            AccPtr<XFLOAT>  ipartMweight(
                    Mweight, sp.nr_dir * sp.nr_psi * sp.nr_trans * sp.iclass_min,
                    (sp.iclass_max-sp.iclass_min+1) * sp.nr_dir * sp.nr_psi * sp.nr_trans);


            AccUtilities::kernel_weights_exponent_coarse(
                    sp.iclass_max-sp.iclass_min+1,
                    pdf_orientation,
                    pdf_orientation_zeros,
                    pdf_offset,
                    pdf_offset_zeros,
                    ipartMweight,
#ifdef _CUDA_ENABLED
                    &(accMLO->devScalars->min_diff2),
#else
                    &op.min_diff2,
#endif
                    sp.nr_dir*sp.nr_psi,
                    sp.nr_trans);


#ifdef _CUDA_ENABLED
            AccUtilities::maxToDevice<XFLOAT>(ipartMweight, &(accMLO->devScalars->max_c));
#else
            XFLOAT weights_max = AccUtilities::getMaxOnDevice<XFLOAT>(ipartMweight);
#endif

            /*
             * Add 50 since we want to stay away from e^88, which approaches the single precision limit.
             * We still want as high numbers as possible to utilize most of the single precision span.
             * Dari - 201710
            */
#ifdef _CUDA_ENABLED
            AccUtilities::kernel_exponentiate_ptr( ipartMweight, &(accMLO->devScalars->max_c) );
#else
            AccUtilities::kernel_exponentiate( ipartMweight, 50 - weights_max);
#endif

            CTIC(accMLO->timer,"sort");
#ifdef _HIP_ENABLED
            DEBUG_HANDLE_ERROR(hipStreamSynchronize(hipStreamPerThread));
#endif

            unsigned long ipart_length = (sp.iclass_max-sp.iclass_min+1) * sp.nr_dir * sp.nr_psi * sp.nr_trans;
            size_t offset = sp.nr_dir * sp.nr_psi * sp.nr_trans * sp.iclass_min;

            if (ipart_length > 1)
            {
                //Wrap the current ipart data in a new pointer
                AccPtr<XFLOAT> unsorted_ipart(
                        Mweight,
                        offset,
                        ipart_length);

                AccPtr<XFLOAT> filtered = ptrFactory.make<XFLOAT>((size_t)unsorted_ipart.getSize());
#if defined(_SYCL_ENABLED) && defined(USE_ONEDPL)
				filtered.setStreamAccType(devAcc);
#endif

                CUSTOM_ALLOCATOR_REGION_NAME("CASDTW_SORTSUM");

                filtered.accAlloc();

#if defined DEBUG_CUDA || defined DEBUG_HIP
                if (unsorted_ipart.getSize()==0)
                    ACC_PTR_DEBUG_FATAL("Unsorted array size zero.\n");  // Hopefully Impossible
#endif
                size_t filteredSize = AccUtilities::filterGreaterZeroOnDevice<XFLOAT>(unsorted_ipart, filtered);

                if (filteredSize == 0)
                {
                    std::cerr << std::endl;
                    std::cerr << " fn_img= " << sp.current_img << std::endl;
                    std::cerr << " adaptive_fraction= " << baseMLO->adaptive_fraction << std::endl;
                    std::cerr << " min_diff2= " << op.min_diff2 << std::endl;

                    pdf_orientation.dumpAccToFile("error_dump_pdf_orientation");
                    pdf_offset.dumpAccToFile("error_dump_pdf_offset");
                    unsorted_ipart.dumpAccToFile("error_dump_filtered");

                    std::cerr << "Dumped data: error_dump_pdf_orientation, error_dump_pdf_orientation and error_dump_unsorted." << std::endl;

                    CRITICAL(ERRFILTEREDZERO); // "filteredSize == 0"
                }
                filtered.setSize(filteredSize);

                AccPtr<XFLOAT> sorted =         ptrFactory.make<XFLOAT>((size_t)filteredSize);
                AccPtr<XFLOAT> cumulative_sum = ptrFactory.make<XFLOAT>((size_t)filteredSize);
#if defined(_SYCL_ENABLED) && defined(USE_ONEDPL)
				sorted.setStreamAccType(devAcc);
				cumulative_sum.setStreamAccType(devAcc);
#endif

                sorted.accAlloc();
                cumulative_sum.accAlloc();

                AccUtilities::sortOnDevice<XFLOAT>(filtered, sorted);
                AccUtilities::scanOnDevice<XFLOAT>(sorted, cumulative_sum);

                CTOC(accMLO->timer,"sort");

#ifdef _CUDA_ENABLED
                if (sigfinalEnabled() && cumulative_sum.getStream() == unsorted_ipart.getStream())
                {
                    // Q5b slice 1 (Q5-5): sum_weight, threshold index, significant weight and ArgMax are computed on the
                    // device; the host reads them in one copy covered by the existing Mcoarse_significant sync.
                    cudaStream_t stream = cumulative_sum.getStream();
                    SigFinalResult *sig_d = sigfinalSlot(accMLO->devScalars);
                    sigfinalEnqueue<XFLOAT>(sorted, cumulative_sum, &unsorted_ipart, (double)(1 - baseMLO->adaptive_fraction),
                            (long long) baseMLO->maximum_significants, sig_d, stream);

                    AccPtr<bool> Mcoarse_significant = ptrFactory.make<bool>(ipart_length);
                    Mcoarse_significant.setHostPtr(&op.Mcoarse_significant.data[offset]);
                    CUSTOM_ALLOCATOR_REGION_NAME("CASDTW_SIG");
                    Mcoarse_significant.deviceAlloc();
                    sigfinalOverThreshold<XFLOAT>(unsorted_ipart, Mcoarse_significant, sig_d, stream);

                    SigFinalResult sig;
                    DEBUG_HANDLE_ERROR(h7s7::d2h(&sig, sig_d, sizeof(SigFinalResult), stream));   // H7-S7: pinned staging
                    Mcoarse_significant.cpToHost();
                    DEBUG_HANDLE_ERROR(cudaStreamSynchronize(stream));

                    op.sum_weight = sig.sum_w;
                    long int my_nr_significant_coarse_samples = (long int) sig.nsig;
                    if (my_nr_significant_coarse_samples == 0)
                    {
                        std::cerr << std::endl;
                        std::cerr << " fn_img= " << sp.current_img << std::endl;
                        std::cerr << " adaptive_fraction= " << baseMLO->adaptive_fraction << std::endl;
                        std::cerr << " threshold= " << (1 - baseMLO->adaptive_fraction) * op.sum_weight << " thresholdIdx= " << sig.idx0 << std::endl;
                        std::cerr << " op.sum_weight[img_id]= " << op.sum_weight << std::endl;
                        std::cerr << " min_diff2= " << op.min_diff2 << std::endl;

                        unsorted_ipart.dumpAccToFile("error_dump_unsorted");
                        filtered.dumpAccToFile("error_dump_filtered");
                        sorted.dumpAccToFile("error_dump_sorted");
                        cumulative_sum.dumpAccToFile("error_dump_cumulative_sum");

                        std::cerr << "Written error_dump_unsorted, error_dump_filtered, error_dump_sorted, and error_dump_cumulative_sum." << std::endl;

                        CRITICAL(ERRNOSIGNIFS); // "my_nr_significant_coarse_samples == 0"
                    }
                    op.max_index.coarseIdx = sig.amax.key;
                    op.max_weight = sig.amax.value;

                    if (baseMLO->mymodel.nr_bodies == 1)
                        DIRECT_A2D_ELEM(baseMLO->exp_metadata, op.metadata_offset, METADATA_NR_SIGN) = (RFLOAT) my_nr_significant_coarse_samples;
                }
                else
#endif
                {
                op.sum_weight = cumulative_sum.getAccValueAt(cumulative_sum.getSize() - 1);

                long int my_nr_significant_coarse_samples;
                size_t thresholdIdx = findThresholdIdxInCumulativeSum<XFLOAT>(cumulative_sum,
                        (1 - baseMLO->adaptive_fraction) * op.sum_weight);

                my_nr_significant_coarse_samples = filteredSize - thresholdIdx;

                if (my_nr_significant_coarse_samples == 0)
                {
                    std::cerr << std::endl;
                    std::cerr << " fn_img= " << sp.current_img << std::endl;
                    std::cerr << " adaptive_fraction= " << baseMLO->adaptive_fraction << std::endl;
                    std::cerr << " threshold= " << (1 - baseMLO->adaptive_fraction) * op.sum_weight << " thresholdIdx= " << thresholdIdx << std::endl;
                    std::cerr << " op.sum_weight[img_id]= " << op.sum_weight << std::endl;
                    std::cerr << " min_diff2= " << op.min_diff2 << std::endl;

                    unsorted_ipart.dumpAccToFile("error_dump_unsorted");
                    filtered.dumpAccToFile("error_dump_filtered");
                    sorted.dumpAccToFile("error_dump_sorted");
                    cumulative_sum.dumpAccToFile("error_dump_cumulative_sum");

                    std::cerr << "Written error_dump_unsorted, error_dump_filtered, error_dump_sorted, and error_dump_cumulative_sum." << std::endl;

                    CRITICAL(ERRNOSIGNIFS); // "my_nr_significant_coarse_samples == 0"
                }

                if (baseMLO->maximum_significants > 0 &&
                        my_nr_significant_coarse_samples > baseMLO->maximum_significants)
                {
                    my_nr_significant_coarse_samples = baseMLO->maximum_significants;
                    thresholdIdx = filteredSize - my_nr_significant_coarse_samples;
                }

                XFLOAT significant_weight = sorted.getAccValueAt(thresholdIdx);

                CTIC(accMLO->timer,"getArgMaxOnDevice");
                std::pair<size_t, XFLOAT> max_pair = AccUtilities::getArgMaxOnDevice<XFLOAT>(unsorted_ipart);
                CTOC(accMLO->timer,"getArgMaxOnDevice");
                op.max_index.coarseIdx = max_pair.first;
                op.max_weight = max_pair.second;

                // Store nr_significant_coarse_samples for this particle
                // Don't do this for multibody, as it would be overwritten for each body,
                // and we also use METADATA_NR_SIGN in the new safeguard for the gold-standard separation
                if (baseMLO->mymodel.nr_bodies == 1)
                    DIRECT_A2D_ELEM(baseMLO->exp_metadata, op.metadata_offset, METADATA_NR_SIGN) = (RFLOAT) my_nr_significant_coarse_samples;

                AccPtr<bool> Mcoarse_significant = ptrFactory.make<bool>(ipart_length);
                Mcoarse_significant.setHostPtr(&op.Mcoarse_significant.data[offset]);

                CUSTOM_ALLOCATOR_REGION_NAME("CASDTW_SIG");
                Mcoarse_significant.deviceAlloc();

#ifdef _HIP_ENABLED
                DEBUG_HANDLE_ERROR(hipStreamSynchronize(hipStreamPerThread));
                arrayOverThreshold<XFLOAT>(unsorted_ipart, Mcoarse_significant, significant_weight);
                Mcoarse_significant.cpToHost();
                DEBUG_HANDLE_ERROR(hipStreamSynchronize(hipStreamPerThread));
#elif _CUDA_ENABLED
                arrayOverThreshold<XFLOAT>(unsorted_ipart, Mcoarse_significant, significant_weight);
                Mcoarse_significant.cpToHost();
                DEBUG_HANDLE_ERROR(cudaStreamSynchronize(cudaStreamPerThread));
#elif defined(_SYCL_ENABLED) && defined(USE_ONEDPL)
				unsorted_ipart.cpToHost();
				unsorted_ipart.streamSync();
				unsorted_ipart.setAccType(accCPU);
				arrayOverThreshold<XFLOAT>(unsorted_ipart, Mcoarse_significant, significant_weight);
#else	// ALTCPU
				arrayOverThreshold<XFLOAT>(unsorted_ipart, Mcoarse_significant, significant_weight);
#endif
                }
            }
            else if (ipart_length == 1)
            {
                op.Mcoarse_significant.data[sp.nr_dir * sp.nr_psi * sp.nr_trans * sp.iclass_min] = 1;
            }
            else
                CRITICAL(ERRNEGLENGTH);
        }
        else
        {

#ifdef _HIP_ENABLED
            for (int exp_iclass = sp.iclass_min; exp_iclass <= sp.iclass_max; exp_iclass++)
                DEBUG_HANDLE_ERROR(hipStreamSynchronize(accMLO->classStreams[exp_iclass]));
            DEBUG_HANDLE_ERROR(hipStreamSynchronize(hipStreamPerThread));
#elif _CUDA_ENABLED
            accMLO->forkToClassStreams(sp.iclass_min, sp.iclass_max);
#elif defined(_SYCL_ENABLED) && defined(USE_ONEDPL)
			if (accMLO->useStream())
				for (int exp_iclass = sp.iclass_min; exp_iclass <= sp.iclass_max; exp_iclass++)
					(accMLO->classStreams[exp_iclass])->waitAll();
			devAcc->waitAll();
#endif

            XFLOAT weights_max = std::numeric_limits<XFLOAT>::lowest();
#ifdef _CUDA_ENABLED
            // Q5b slice 2: with a single active class (every 3D auto-refine) the maximum stays on the device and the
            // exponentiation and min_diff2 update read it there, so no blocking readback is needed.
            int nr_active_fine_classes = 0;
            for (unsigned long exp_iclass = sp.iclass_min; exp_iclass <= sp.iclass_max; exp_iclass++)
                if ((baseMLO->mymodel.pdf_class[exp_iclass] > 0.) && (FPCMasks[exp_iclass].weightNum > 0))
                    nr_active_fine_classes++;
            const bool fine_max_on_device = scalarBatchEnabled() && nr_active_fine_classes == 1;
#endif

            for (unsigned long exp_iclass = sp.iclass_min; exp_iclass <= sp.iclass_max; exp_iclass++) // TODO could use classStreams
            {
                if ((baseMLO->mymodel.pdf_class[exp_iclass] > 0.) && (FPCMasks[exp_iclass].weightNum > 0) )
                {
                    // Use the constructed mask to build a partial (class-specific) input
                    // (until now, PassWeights has been an empty placeholder. We now create class-partials pointing at it, and start to fill it with stuff)

                    IndexedDataArray thisClassPassWeights(PassWeights,FPCMasks[exp_iclass]);

                    AccPtr<XFLOAT> pdf_orientation_class =       ptrFactory.make<XFLOAT>(sp.nr_dir*sp.nr_psi),
                                   pdf_offset_class =            ptrFactory.make<XFLOAT>(sp.nr_trans);
                    AccPtr<bool>   pdf_orientation_zeros_class = ptrFactory.make<bool>(sp.nr_dir*sp.nr_psi),
                                   pdf_offset_zeros_class =      ptrFactory.make<bool>(sp.nr_trans);
#if defined(_SYCL_ENABLED) && defined(USE_ONEDPL)
					pdf_orientation_class.setStreamAccType(devAcc);
					pdf_offset_class.setStreamAccType(devAcc);
					pdf_orientation_zeros_class.setStreamAccType(devAcc);
					pdf_offset_zeros_class.setStreamAccType(devAcc);
#endif


                    pdf_orientation_class      .setAccPtr(&((~pdf_orientation)      [(exp_iclass-sp.iclass_min)*sp.nr_dir*sp.nr_psi]));
                    pdf_orientation_zeros_class.setAccPtr(&((~pdf_orientation_zeros)[(exp_iclass-sp.iclass_min)*sp.nr_dir*sp.nr_psi]));

                    pdf_offset_class           .setAccPtr(&((~pdf_offset)           [(exp_iclass-sp.iclass_min)*sp.nr_trans]));
                    pdf_offset_zeros_class     .setAccPtr(&((~pdf_offset_zeros)     [(exp_iclass-sp.iclass_min)*sp.nr_trans]));

                    thisClassPassWeights.weights.setStream(accMLO->classStreams[exp_iclass]);

                    AccUtilities::kernel_exponentiate_weights_fine(
                            ~pdf_orientation_class,
                            ~pdf_orientation_zeros_class,
                            ~pdf_offset_class,
                            ~pdf_offset_zeros_class,
                            ~thisClassPassWeights.weights,
#ifdef _CUDA_ENABLED
                            &(accMLO->devScalars->min_diff2),
#else
                            &op.min_diff2,
#endif
                            sp.nr_oversampled_rot,
                            sp.nr_oversampled_trans,
                            ~thisClassPassWeights.rot_id,
                            ~thisClassPassWeights.trans_idx,
                            ~FPCMasks[exp_iclass].jobOrigin,
                            ~FPCMasks[exp_iclass].jobExtent,
                            FPCMasks[exp_iclass].jobNum,
                            accMLO->classStreams[exp_iclass]);

#ifdef _CUDA_ENABLED
                    if (fine_max_on_device)
                        AccUtilities::maxToDevice<XFLOAT>(thisClassPassWeights.weights, &(accMLO->devScalars->fine_wmax));
                    else
#endif
                    {
                    XFLOAT m = AccUtilities::getMaxOnDevice<XFLOAT>(thisClassPassWeights.weights);

                    if (m > weights_max)
                        weights_max = m;
                    }
                }
            }

            for (unsigned long exp_iclass = sp.iclass_min; exp_iclass <= sp.iclass_max; exp_iclass++) // TODO could use classStreams
            {
                if ((baseMLO->mymodel.pdf_class[exp_iclass] > 0.) && (FPCMasks[exp_iclass].weightNum > 0) )
                {
                    IndexedDataArray thisClassPassWeights(PassWeights,FPCMasks[exp_iclass]);

                    thisClassPassWeights.weights.setStream(accMLO->classStreams[exp_iclass]);
                    /*
                     * Add 50 since we want to stay away from e^88, which approaches the single precision limit.
                     * We still want as high numbers as possible to utilize most of the single precision span.
                     * Dari - 201710
                    */
#ifdef _CUDA_ENABLED
                    if (fine_max_on_device)
                        AccUtilities::kernel_exponentiate_ptr<XFLOAT>(thisClassPassWeights.weights, &(accMLO->devScalars->fine_wmax));
                    else
#endif
                    AccUtilities::kernel_exponentiate( thisClassPassWeights.weights, 50 - weights_max );
                }
            }

#ifndef _CUDA_ENABLED
            op.min_diff2 += 50 - weights_max;
#endif
#ifdef _HIP_ENABLED
            for (unsigned long exp_iclass = sp.iclass_min; exp_iclass <= sp.iclass_max; exp_iclass++)
                DEBUG_HANDLE_ERROR(hipStreamSynchronize(accMLO->classStreams[exp_iclass]));
            DEBUG_HANDLE_ERROR(hipStreamSynchronize(hipStreamPerThread));
#elif _CUDA_ENABLED
            accMLO->joinFromClassStreams(sp.iclass_min, sp.iclass_max);
            if (fine_max_on_device)
                cuda_kernel_update_min_diff2_ptr<<<1,1,0,cudaStreamPerThread>>>(&(accMLO->devScalars->fine_wmax), &(accMLO->devScalars->min_diff2));
            else
            cuda_kernel_update_min_diff2_byval<<<1,1,0,cudaStreamPerThread>>>(weights_max, &(accMLO->devScalars->min_diff2));
#elif defined(_SYCL_ENABLED) && defined(USE_ONEDPL)
			if (accMLO->useStream())
				for (unsigned long exp_iclass = sp.iclass_min; exp_iclass <= sp.iclass_max; exp_iclass++)
					(accMLO->classStreams[exp_iclass])->waitAll();
			devAcc->waitAll();
#endif

            if(baseMLO->is_som_iter) {
                op.sum_weight_class.resize(baseMLO->mymodel.nr_classes, 0);

                for (unsigned long exp_iclass = sp.iclass_min;
                     exp_iclass <= sp.iclass_max; exp_iclass++) // TODO could use classStreams
                {
                    if ((baseMLO->mymodel.pdf_class[exp_iclass] > 0.) &&
                        (FPCMasks[exp_iclass].weightNum > 0)) {
                        IndexedDataArray thisClassPassWeights(PassWeights, FPCMasks[exp_iclass]);
                        op.sum_weight_class[exp_iclass] = AccUtilities::getSumOnDevice(thisClassPassWeights.weights);
                    }
                }
            }

            PassWeights.weights.cpToHost(); // note that the host-pointer is shared: we're copying to Mweight.

            CTIC(accMLO->timer,"sort");
#ifdef _HIP_ENABLED
            DEBUG_HANDLE_ERROR(hipStreamSynchronize(hipStreamPerThread));
#elif _CUDA_ENABLED
            DEBUG_HANDLE_ERROR(cudaStreamSynchronize(cudaStreamPerThread));
#elif defined(_SYCL_ENABLED) && defined(USE_ONEDPL)
			devAcc->waitAll();
#endif
            size_t weightSize = PassWeights.weights.getSize();
            AccPtr<XFLOAT> sorted =         ptrFactory.make<XFLOAT>((size_t)weightSize);
            AccPtr<XFLOAT> cumulative_sum = ptrFactory.make<XFLOAT>((size_t)weightSize);
#if defined(_SYCL_ENABLED) && defined(USE_ONEDPL)
			sorted.setStreamAccType(devAcc);
			cumulative_sum.setStreamAccType(devAcc);
#endif

            CUSTOM_ALLOCATOR_REGION_NAME("CASDTW_FINE");

            sorted.accAlloc();
            cumulative_sum.accAlloc();

            AccUtilities::sortOnDevice<XFLOAT>(PassWeights.weights, sorted);
            AccUtilities::scanOnDevice<XFLOAT>(sorted, cumulative_sum);
            CTOC(accMLO->timer,"sort");

            if(baseMLO->adaptive_oversampling!=0)
            {
#ifdef _CUDA_ENABLED
              if (sigfinalEnabled() && cumulative_sum.getStream() == PassWeights.weights.getStream())
              {
                // Q5b slice 1 (Q5-5): one device finalisation and one readback instead of four blocking readbacks.
                cudaStream_t stream = cumulative_sum.getStream();
                SigFinalResult *sig_d = sigfinalSlot(accMLO->devScalars);
                sigfinalEnqueue<XFLOAT>(sorted, cumulative_sum, &PassWeights.weights, (double)(1 - baseMLO->adaptive_fraction),
                        0LL, sig_d, stream);
                SigFinalResult sig;
                DEBUG_HANDLE_ERROR(h7s7::d2h(&sig, sig_d, sizeof(SigFinalResult), stream));   // H7-S7: pinned staging
                DEBUG_HANDLE_ERROR(cudaStreamSynchronize(stream));
                op.sum_weight = sig.sum_w;

                if (op.sum_weight==0)
                {
                    std::cerr << std::endl;
                    std::cerr << " fn_img= " << sp.current_img << std::endl;
                    std::cerr << " op.part_id= " << op.part_id << std::endl;
                    std::cerr << " op.min_diff2= " << op.min_diff2 << std::endl;
                    int group_id = baseMLO->mydata.getGroupId(op.part_id);
                    std::cerr << " group_id= " << group_id << std::endl;
                    int optics_group = baseMLO->mydata.getOpticsGroup(op.part_id);
                    std::cerr << " optics_group= " << optics_group << std::endl;
                    std::cerr << " ml_model.scale_correction[group_id]= " << baseMLO->mymodel.scale_correction[group_id] << std::endl;
                    std::cerr << " exp_significant_weight= " << op.significant_weight << std::endl;
                    std::cerr << " exp_max_weight= " << op.max_weight << std::endl;
                    std::cerr << " ml_model.sigma2_noise[optics_group]= " << baseMLO->mymodel.sigma2_noise[optics_group] << std::endl;
                    CRITICAL(ERRSUMWEIGHTZERO); //"op.sum_weight[img_id]==0"
                }

                my_significant_weight = sig.sigw;
                op.max_index.fineIdx = PassWeights.ihidden_overs[sig.amax.key];
                op.max_weight = sig.amax.value;
              }
              else
#endif
              {
                op.sum_weight = cumulative_sum.getAccValueAt(cumulative_sum.getSize() - 1);

                if (op.sum_weight==0)
                {
                    std::cerr << std::endl;
                    std::cerr << " fn_img= " << sp.current_img << std::endl;
                    std::cerr << " op.part_id= " << op.part_id << std::endl;
                    std::cerr << " op.min_diff2= " << op.min_diff2 << std::endl;
                    int group_id = baseMLO->mydata.getGroupId(op.part_id);
                    std::cerr << " group_id= " << group_id << std::endl;
                    int optics_group = baseMLO->mydata.getOpticsGroup(op.part_id);
                    std::cerr << " optics_group= " << optics_group << std::endl;
                    std::cerr << " ml_model.scale_correction[group_id]= " << baseMLO->mymodel.scale_correction[group_id] << std::endl;
                    std::cerr << " exp_significant_weight= " << op.significant_weight << std::endl;
                    std::cerr << " exp_max_weight= " << op.max_weight << std::endl;
                    std::cerr << " ml_model.sigma2_noise[optics_group]= " << baseMLO->mymodel.sigma2_noise[optics_group] << std::endl;
                    CRITICAL(ERRSUMWEIGHTZERO); //"op.sum_weight[img_id]==0"
                }

                size_t thresholdIdx = findThresholdIdxInCumulativeSum<XFLOAT>(cumulative_sum, (1 - baseMLO->adaptive_fraction) * op.sum_weight);
                my_significant_weight = sorted.getAccValueAt(thresholdIdx);

                CTIC(accMLO->timer,"getArgMaxOnDevice");
                std::pair<size_t, XFLOAT> max_pair = AccUtilities::getArgMaxOnDevice<XFLOAT>(PassWeights.weights);
                CTOC(accMLO->timer,"getArgMaxOnDevice");
                op.max_index.fineIdx = PassWeights.ihidden_overs[max_pair.first];
                op.max_weight = max_pair.second;
              }
            }
            else
            {
                my_significant_weight = sorted.getAccValueAt(0);
                if (baseMLO->do_skip_align)
                {
                    // I95: without oversampling the coarse pass's sum/max belong to its own exponent shift (and are
                    // never set when a particle has a single hidden state, e.g. the random seed class of iteration 1).
                    // Take them from the weights that storeWeightedSums actually uses, as the CPU path does.
                    op.sum_weight = cumulative_sum.getAccValueAt(cumulative_sum.getSize() - 1);
                    if (op.sum_weight == 0)
                    {
                        fprintf(stderr, "I95_ZERO part=%lu weights=%zu iclass=[%lu,%lu] itrans=%lu w0=%g pdf_off=%g pdf_off_zero=%d sigma2_off=%g old_off=(%g,%g) tr=(%g,%g) prior=(%g,%g)\n",
                                op.part_id, weightSize, sp.iclass_min, sp.iclass_max, sp.itrans_min, (double)PassWeights.weights.getHostPtr()[0],
                                (double)pdf_offset.getHostPtr()[0], (int)pdf_offset_zeros.getHostPtr()[0],
                                (double)baseMLO->mymodel.sigma2_offset, (double)XX(op.old_offset), (double)YY(op.old_offset),
                                (double)baseMLO->sampling.translations_x[sp.itrans_min], (double)baseMLO->sampling.translations_y[sp.itrans_min],
                                (double)XX(op.prior), (double)YY(op.prior));
                        CRITICAL(ERRSUMWEIGHTZERO);
                    }
                    std::pair<size_t, XFLOAT> max_pair = AccUtilities::getArgMaxOnDevice<XFLOAT>(PassWeights.weights);
                    op.max_index.fineIdx = PassWeights.ihidden_overs[max_pair.first];
                    op.max_index.coarseIdx = op.max_index.fineIdx;   // one sample per coarse point
                    op.max_weight = max_pair.second;
                }
            }
        }
        CTOC(accMLO->timer,"sumweight1");
    }

    op.significant_weight = (RFLOAT) my_significant_weight;

#ifdef TIMING
	if (op.part_id == baseMLO->exp_my_first_part_id)
	{
		if (exp_ipass == 0) baseMLO->timer.toc(baseMLO->TIMING_ESP_WEIGHT1);
		else baseMLO->timer.toc(baseMLO->TIMING_ESP_WEIGHT2);
	}
#endif
}

// ----------------------------------------------------------------------------
// -------------------------- storeWeightedSums -------------------------------
// ----------------------------------------------------------------------------
template<class MlClass>
void storeWeightedSums(OptimisationParamters &op, SamplingParameters &sp,
						MlOptimiser *baseMLO,
						MlClass *accMLO,
						IndexedDataArray &FinePassWeights,
						ProjectionParams &ProjectionData,
						std::vector<IndexedDataArrayMask > &FPCMasks,
						AccPtrFactory ptrFactory,
						int ibody, AccPtrBundle &bundleSWS)
{
#ifdef TIMING
	if (op.part_id == baseMLO->exp_my_first_part_id)
		baseMLO->timer.tic(baseMLO->TIMING_ESP_WSUM);
#endif
	CTIC(accMLO->timer,"store_init");

	// Re-do below because now also want unmasked images AND if (stricht_highres_exp >0.) then may need to resize
	std::vector<MultidimArray<Complex > > dummy;
	std::vector<std::vector<MultidimArray<Complex > > > dummy2;
	MultidimArray<RFLOAT> exp_local_STMulti;
	bool do_subtomo_correction = YSIZE(op.FstMulti) > 1;

	acc_stage_timer::Scope *_sws = new acc_stage_timer::Scope(acc_stage_timer::SW_PRECALC);
	baseMLO->precalculateShiftedImagesCtfsAndInvSigma2s(false, true, op.part_id, sp.current_oversampling, op.metadata_offset, // inserted SHWS 12112015
			sp.itrans_min, sp.itrans_max, op.Fimg, op.Fimg_nomask, op.Fctf, op.old_offset, dummy2, dummy2,
			op.local_Fctf, op.local_sqrtXi2, op.local_Minvsigma2, op.FstMulti, exp_local_STMulti);

    delete _sws; _sws = new acc_stage_timer::Scope(acc_stage_timer::SW_INIT);
    int group_id = baseMLO->mydata.getGroupId(op.part_id);
    int optics_group = baseMLO->mydata.getOpticsGroup(op.part_id);
    RFLOAT my_pixel_size = baseMLO->mydata.getImagePixelSize(op.part_id);
    int my_image_size = baseMLO->mydata.getOpticsImageSize(optics_group);

    // In doThreadPrecalculateShiftedImagesCtfsAndInvSigma2s() the origin of the op.local_Minvsigma2s was omitted.
    // Set those back here
    DIRECT_MULTIDIM_ELEM(op.local_Minvsigma2, 0) = 1. / (baseMLO->sigma2_fudge * DIRECT_A1D_ELEM(baseMLO->mymodel.sigma2_noise[optics_group], 0));

	// For norm_correction and scale_correction of all images of this particle
	RFLOAT exp_wsum_norm_correction = 0.;
	RFLOAT exp_wsum_scale_correction_XA = 0., exp_wsum_scale_correction_AA = 0.;
	RFLOAT thr_wsum_signal_product_spectra = 0., thr_wsum_reference_power_spectra = 0.;
	MultidimArray<RFLOAT> thr_wsum_sigma2_noise, thr_wsum_ctf2, thr_wsum_stMulti;

    thr_wsum_sigma2_noise.initZeros(baseMLO->image_full_size[optics_group]/2 + 1);
    thr_wsum_ctf2.initZeros(baseMLO->image_full_size[optics_group]/2 + 1);
    if (do_subtomo_correction)
        thr_wsum_stMulti.initZeros(baseMLO->image_full_size[optics_group]/2 + 1);

	std::vector<RFLOAT> oversampled_translations_x, oversampled_translations_y, oversampled_translations_z;
	bool have_warned_small_scale = false;

	// Make local copies of weighted sums (except BPrefs, which are too big)
	// so that there are not too many mutex locks below
	std::vector<MultidimArray<RFLOAT> > thr_wsum_pdf_direction;
	std::vector<RFLOAT> thr_wsum_norm_correction, thr_wsum_pdf_class, thr_wsum_prior_offsetx_class, thr_wsum_prior_offsety_class;
	RFLOAT thr_wsum_sigma2_offset, thr_sumw_group;
	MultidimArray<RFLOAT> thr_metadata, zeroArray;
	// wsum_pdf_direction is a 1D-array (of length sampling.NrDirections()) for each class
	// BB3: sparse per-thread pdf_direction sums (RELION_BB3_SPARSE=0 = dense original). A zero-maintained thread-local
	// scratch row per class/body plus the list of touched directions; the critical section adds only touched entries.
	// Untouched entries would add +0.0 to non-negative sums, so the result is bitwise identical.
	static const bool bb3_sparse = !(std::getenv("RELION_BB3_SPARSE") != nullptr && std::getenv("RELION_BB3_SPARSE")[0] == '0');
	thread_local std::vector<std::vector<RFLOAT> > bb3_val;
	thread_local std::vector<std::vector<unsigned char> > bb3_mark;
	thread_local std::vector<std::vector<long> > bb3_touched;
	const size_t bb3_rows = (size_t)baseMLO->mymodel.nr_classes * baseMLO->mymodel.nr_bodies;
	const size_t bb3_ndir = baseMLO->sampling.NrDirections();
	if (bb3_sparse)
	{
		if (bb3_val.size() != bb3_rows) { bb3_val.assign(bb3_rows, {}); bb3_mark.assign(bb3_rows, {}); bb3_touched.assign(bb3_rows, {}); }
		for (size_t r = 0; r < bb3_rows; r++)
			if (bb3_val[r].size() != bb3_ndir)
			{
				bb3_val[r].assign(bb3_ndir, 0.); bb3_mark[r].assign(bb3_ndir, 0); bb3_touched[r].clear();
			}
	}
	else
	{
		zeroArray.initZeros(bb3_ndir);
		thr_wsum_pdf_direction.resize(bb3_rows, zeroArray);
	}
	// sumw_group is a RFLOAT for each group
	thr_sumw_group= 0.;
	// wsum_pdf_class is a RFLOAT for each class
	thr_wsum_pdf_class.resize(baseMLO->mymodel.nr_classes, 0.);
	if (baseMLO->mymodel.ref_dim == 2)
	{
		thr_wsum_prior_offsetx_class.resize(baseMLO->mymodel.nr_classes, 0.);
		thr_wsum_prior_offsety_class.resize(baseMLO->mymodel.nr_classes, 0.);
	}
	// wsum_sigma2_offset is just a RFLOAT
	thr_wsum_sigma2_offset = 0.;
	CTOC(accMLO->timer,"store_init");

#ifdef _SYCL_ENABLED
	deviceStream_t devAcc = accMLO->getSyclDevice();
#endif
	/*=======================================================================================
	                           COLLECT 2 AND SET METADATA
	=======================================================================================*/

	delete _sws; _sws = new acc_stage_timer::Scope(acc_stage_timer::SW_COLLECT2);
	CTIC(accMLO->timer,"collect_data_2");
	unsigned long nr_transes = sp.nr_trans*sp.nr_oversampled_trans;
	unsigned long nr_fake_classes = (sp.iclass_max-sp.iclass_min+1);
	unsigned long oversamples = sp.nr_oversampled_trans * sp.nr_oversampled_rot;
	std::vector<long int> block_nums(nr_fake_classes);

    // here we introduce offsets for the oo_transes in an array as it is more efficient to
    // copy one big array to/from GPU rather than four small arrays
    size_t otrans_x      = 0*(size_t)nr_fake_classes*nr_transes;
    size_t otrans_y      = 1*(size_t)nr_fake_classes*nr_transes;
    size_t otrans_z      = 2*(size_t)nr_fake_classes*nr_transes;
    size_t otrans_x2y2z2 = 3*(size_t)nr_fake_classes*nr_transes;

    // Allocate space for all classes, so that we can pre-calculate data for all classes, copy in one operation, call kenrels on all classes, and copy back in one operation
    AccPtr<XFLOAT>          oo_otrans = ptrFactory.make<XFLOAT>((size_t)nr_fake_classes*nr_transes*4);

    oo_otrans.allAlloc();

    int sumBlockNum =0;

    CTIC(accMLO->timer,"collect_data_2_pre_kernel");
    for (unsigned long exp_iclass = sp.iclass_min; exp_iclass <= sp.iclass_max; exp_iclass++)
    {
        unsigned long fake_class = exp_iclass-sp.iclass_min; // if we only have the third class to do, the third class will be the "first" we do, i.e. the "fake" first.
        if ((baseMLO->mymodel.pdf_class[exp_iclass] == 0.) || (ProjectionData.class_entries[exp_iclass] == 0) )
            continue;

        // Use the constructed mask to construct a partial class-specific input
        IndexedDataArray thisClassFinePassWeights(FinePassWeights,FPCMasks[exp_iclass]);

        // Re-define the job-partition of the indexedArray of weights so that the collect-kernel can work with it.
        block_nums[fake_class] = makeJobsForCollect(thisClassFinePassWeights, FPCMasks[exp_iclass], ProjectionData.orientation_num[exp_iclass]);

        bundleSWS.pack(FPCMasks[exp_iclass].jobOrigin);
        bundleSWS.pack(FPCMasks[exp_iclass].jobExtent);

        sumBlockNum+=block_nums[fake_class];

        RFLOAT myprior_x(0.), myprior_y(0.), myprior_z(0.), old_offset_z(0.);
        RFLOAT old_offset_x = XX(op.old_offset);
        RFLOAT old_offset_y = YY(op.old_offset);

        if (baseMLO->mymodel.ref_dim == 2 && baseMLO->mymodel.nr_bodies == 1)
        {
            myprior_x = XX(baseMLO->mymodel.prior_offset_class[exp_iclass]);
            myprior_y = YY(baseMLO->mymodel.prior_offset_class[exp_iclass]);
        }
        else
        {
            myprior_x = XX(op.prior);
            myprior_y = YY(op.prior);
            if (accMLO->shiftsIs3D)
            {
                myprior_z = ZZ(op.prior);
                old_offset_z = ZZ(op.old_offset);
            }
        }

        /*======================================================
                            COLLECT 2
        ======================================================*/

        //Pregenerate oversampled translation objects for kernel-call
        for (long int itrans = 0, iitrans = 0; itrans < sp.nr_trans; itrans++)
        {
            baseMLO->sampling.getTranslationsInPixel(itrans + i95TransBase(baseMLO, sp), baseMLO->adaptive_oversampling, my_pixel_size,
                    oversampled_translations_x, oversampled_translations_y, oversampled_translations_z,
                    (baseMLO->do_helical_refine) && (! baseMLO->ignore_helical_symmetry));
            for (long int iover_trans = 0; iover_trans < sp.nr_oversampled_trans; iover_trans++, iitrans++)
            {

                double zshift = 0.;
                double xshift = old_offset_x + oversampled_translations_x[iover_trans];
                double yshift = old_offset_y + oversampled_translations_y[iover_trans];
                if (accMLO->shiftsIs3D)
                    zshift = old_offset_z + oversampled_translations_z[iover_trans];

                oo_otrans[otrans_x+fake_class*nr_transes+iitrans] = xshift;
                oo_otrans[otrans_y+fake_class*nr_transes+iitrans] = yshift;
                if (accMLO->shiftsIs3D)
                    oo_otrans[otrans_z+fake_class*nr_transes+iitrans] = zshift;

                // Calculate the vector length of myprior
                RFLOAT mypriors_len2 = myprior_x * myprior_x + myprior_y * myprior_y;
                if (accMLO->shiftsIs3D)
                    mypriors_len2 += myprior_z * myprior_z;

                // If it is doing helical refinement AND Cartesian vector myprior has a length > 0, transform the vector to its helical coordinates
                if ( (baseMLO->do_helical_refine) && (! baseMLO->ignore_helical_symmetry) && (mypriors_len2 > 0.00001) )
                {
                    RFLOAT rot_deg = DIRECT_A2D_ELEM(baseMLO->exp_metadata, op.metadata_offset, METADATA_ROT);
                    RFLOAT tilt_deg = DIRECT_A2D_ELEM(baseMLO->exp_metadata, op.metadata_offset, METADATA_TILT);
                    RFLOAT psi_deg = DIRECT_A2D_ELEM(baseMLO->exp_metadata, op.metadata_offset, METADATA_PSI);
                    transformCartesianAndHelicalCoords(myprior_x, myprior_y, myprior_z, myprior_x, myprior_y, myprior_z, rot_deg, tilt_deg, psi_deg,
                                                       (accMLO->shiftsIs3D) ? (3) : (2), CART_TO_HELICAL_COORDS);
                }

                RFLOAT diffx = 0.;
                if ( (! baseMLO->do_helical_refine) || (baseMLO->ignore_helical_symmetry) )
                    diffx = myprior_x - xshift;
                RFLOAT diffy = myprior_y - yshift;
                RFLOAT diffz = 0;
                if (accMLO->shiftsIs3D)
                    diffz = myprior_z - zshift;

                oo_otrans[otrans_x2y2z2+fake_class*nr_transes+iitrans] = diffx*diffx + diffy*diffy + diffz*diffz;

            }
        }
    }

    bundleSWS.cpToDevice();
    oo_otrans.cpToDevice();

#ifdef _HIP_ENABLED
    DEBUG_HANDLE_ERROR(hipStreamSynchronize(hipStreamPerThread));
#endif

    // here we introduce offsets for the clases in an array as it is more efficient to
    // copy one big array to/from GPU rather than four small arrays
    size_t offsetx_class = 0*(size_t)sumBlockNum;
    size_t offsety_class = 1*(size_t)sumBlockNum;
    size_t offsetz_class = 2*(size_t)sumBlockNum;
    size_t sigma2_offset = 3*(size_t)sumBlockNum;

    AccPtr<XFLOAT>                      p_weights = ptrFactory.make<XFLOAT>((size_t)sumBlockNum);
    AccPtr<XFLOAT> p_thr_wsum_prior_offsetxyz_class = ptrFactory.make<XFLOAT>((size_t)sumBlockNum*4);

    p_weights.allAlloc();
    p_thr_wsum_prior_offsetxyz_class.allAlloc();
    CTOC(accMLO->timer,"collect_data_2_pre_kernel");
    int partial_pos=0;

    for (long int exp_iclass = sp.iclass_min; exp_iclass <= sp.iclass_max; exp_iclass++)
    {
        long int fake_class = exp_iclass-sp.iclass_min; // if we only have the third class to do, the third class will be the "first" we do, i.e. the "fake" first.
        if ((baseMLO->mymodel.pdf_class[exp_iclass] == 0.) || (ProjectionData.class_entries[exp_iclass] == 0) )
            continue;

        // Use the constructed mask to construct a partial class-specific input
        IndexedDataArray thisClassFinePassWeights(FinePassWeights,FPCMasks[exp_iclass]);

        long int cpos=fake_class*nr_transes;
        int block_num = block_nums[fake_class];

        runCollect2jobs(block_num,
                    &(~oo_otrans)[otrans_x+cpos],          // otrans-size -> make const
                    &(~oo_otrans)[otrans_y+cpos],          // otrans-size -> make const
                    &(~oo_otrans)[otrans_z+cpos],          // otrans-size -> make const
                    &(~oo_otrans)[otrans_x2y2z2+cpos], // otrans-size -> make const
                    ~thisClassFinePassWeights.weights,
                    (XFLOAT)op.significant_weight,
                    (XFLOAT)op.sum_weight,
                    sp.nr_trans,
                    sp.nr_oversampled_trans,
                    sp.nr_oversampled_rot,
                    oversamples,
                    (baseMLO->do_skip_align || baseMLO->do_skip_rotate ),
                    &(~p_weights)[partial_pos],
                    &(~p_thr_wsum_prior_offsetxyz_class)[offsetx_class+partial_pos],
                    &(~p_thr_wsum_prior_offsetxyz_class)[offsety_class+partial_pos],
                    &(~p_thr_wsum_prior_offsetxyz_class)[offsetz_class+partial_pos],
                    &(~p_thr_wsum_prior_offsetxyz_class)[sigma2_offset+partial_pos],
                    ~thisClassFinePassWeights.rot_idx,
                    ~thisClassFinePassWeights.trans_idx,
                    ~FPCMasks[exp_iclass].jobOrigin,
                    ~FPCMasks[exp_iclass].jobExtent,
                    accMLO->dataIs3D,
#ifdef _HIP_ENABLED
                    hipStreamPerThread);
        LAUNCH_PRIVATE_ERROR(hipGetLastError(),accMLO->errorStatus);
#else
                    cudaStreamPerThread);
        LAUNCH_PRIVATE_ERROR(cudaGetLastError(),accMLO->errorStatus);
#endif

        partial_pos+=block_num;
    }

    CTIC(accMLO->timer,"collect_data_2_post_kernel");
    p_weights.cpToHost();
    p_thr_wsum_prior_offsetxyz_class.cpToHost();

#ifdef _HIP_ENABLED
    DEBUG_HANDLE_ERROR(hipStreamSynchronize(hipStreamPerThread));
#else
    DEBUG_HANDLE_ERROR(cudaStreamSynchronize(cudaStreamPerThread));
#endif
    int iorient = 0;
    partial_pos=0;
    for (long int iclass = sp.iclass_min; iclass <= sp.iclass_max; iclass++)
    {
        long int fake_class = iclass-sp.iclass_min; // if we only have the third class to do, the third class will be the "first" we do, i.e. the "fake" first.
        if ((baseMLO->mymodel.pdf_class[iclass] == 0.) || (ProjectionData.class_entries[iclass] == 0) )
            continue;
        int block_num = block_nums[fake_class];

        for (long int n = partial_pos; n < partial_pos+block_num; n++)
        {
            iorient= FinePassWeights.rot_id[FPCMasks[iclass].jobOrigin[n-partial_pos]+FPCMasks[iclass].firstPos];
            long int mydir, idir=floor(iorient/sp.nr_psi);
            if (baseMLO->mymodel.orientational_prior_mode == NOPRIOR)
                mydir = idir;
            else
                mydir = op.pointer_dir_nonzeroprior[idir];

            // store partials according to indices of the relevant dimension
            unsigned ithr_wsum_pdf_direction = baseMLO->mymodel.nr_bodies > 1 ? ibody : iclass;
            if (bb3_sparse)
            {
                if (!bb3_mark[ithr_wsum_pdf_direction][mydir]) { bb3_mark[ithr_wsum_pdf_direction][mydir] = 1; bb3_touched[ithr_wsum_pdf_direction].push_back(mydir); }
                bb3_val[ithr_wsum_pdf_direction][mydir] += p_weights[n];
            }
            else
                DIRECT_MULTIDIM_ELEM(thr_wsum_pdf_direction[ithr_wsum_pdf_direction], mydir) += p_weights[n];
            thr_sumw_group                                                               += p_weights[n];
            thr_wsum_pdf_class[iclass]                                                   += p_weights[n];

            thr_wsum_sigma2_offset                                                       += my_pixel_size * my_pixel_size * p_thr_wsum_prior_offsetxyz_class[sigma2_offset+n];

            if (baseMLO->mymodel.ref_dim == 2)
            {
                thr_wsum_prior_offsetx_class[iclass] += my_pixel_size * p_thr_wsum_prior_offsetxyz_class[offsetx_class+n];
                thr_wsum_prior_offsety_class[iclass] += my_pixel_size * p_thr_wsum_prior_offsetxyz_class[offsety_class+n];
            }
        }
        partial_pos+=block_num;
    } // end loop iclass
    CTOC(accMLO->timer,"collect_data_2_post_kernel");

	/*======================================================
	                     SET METADATA
	======================================================*/

	std::vector< RFLOAT> oversampled_rot, oversampled_tilt, oversampled_psi;
    CTIC(accMLO->timer,"setMetadata");

    if(baseMLO->adaptive_oversampling!=0)
        op.max_index.fineIndexToFineIndices(sp); // set partial indices corresponding to the found max_index, to be used below
    else
        op.max_index.coarseIndexToCoarseIndices(sp);

    baseMLO->sampling.getTranslationsInPixel(op.max_index.itrans + i95TransBase(baseMLO, sp), baseMLO->adaptive_oversampling, my_pixel_size,
            oversampled_translations_x, oversampled_translations_y, oversampled_translations_z,
            (baseMLO->do_helical_refine) && (! baseMLO->ignore_helical_symmetry));

    //TODO We already have rot, tilt and psi don't calculated them again
    if(baseMLO->do_skip_align || baseMLO->do_skip_rotate)
           baseMLO->sampling.getOrientations(sp.idir_min, sp.ipsi_min, baseMLO->adaptive_oversampling, oversampled_rot, oversampled_tilt, oversampled_psi,
                   op.pointer_dir_nonzeroprior, op.directions_prior, op.pointer_psi_nonzeroprior, op.psi_prior);
    else
           baseMLO->sampling.getOrientations(op.max_index.idir, op.max_index.ipsi, baseMLO->adaptive_oversampling, oversampled_rot, oversampled_tilt, oversampled_psi,
                op.pointer_dir_nonzeroprior, op.directions_prior, op.pointer_psi_nonzeroprior, op.psi_prior);

    baseMLO->sampling.getOrientations(op.max_index.idir + i95DirBase(baseMLO, sp), op.max_index.ipsi + i95DirBase(baseMLO, sp),
            baseMLO->adaptive_oversampling, oversampled_rot, oversampled_tilt, oversampled_psi,
            op.pointer_dir_nonzeroprior, op.directions_prior, op.pointer_psi_nonzeroprior, op.psi_prior);

    RFLOAT rot = oversampled_rot[op.max_index.ioverrot];
    RFLOAT tilt = oversampled_tilt[op.max_index.ioverrot];
    RFLOAT psi = oversampled_psi[op.max_index.ioverrot];

    int icol_rot  = (baseMLO->mymodel.nr_bodies == 1) ? METADATA_ROT  : 0 + METADATA_LINE_LENGTH_BEFORE_BODIES + (ibody) * METADATA_NR_BODY_PARAMS;
    int icol_tilt = (baseMLO->mymodel.nr_bodies == 1) ? METADATA_TILT : 1 + METADATA_LINE_LENGTH_BEFORE_BODIES + (ibody) * METADATA_NR_BODY_PARAMS;
    int icol_psi  = (baseMLO->mymodel.nr_bodies == 1) ? METADATA_PSI  : 2 + METADATA_LINE_LENGTH_BEFORE_BODIES + (ibody) * METADATA_NR_BODY_PARAMS;
    int icol_xoff = (baseMLO->mymodel.nr_bodies == 1) ? METADATA_XOFF : 3 + METADATA_LINE_LENGTH_BEFORE_BODIES + (ibody) * METADATA_NR_BODY_PARAMS;
    int icol_yoff = (baseMLO->mymodel.nr_bodies == 1) ? METADATA_YOFF : 4 + METADATA_LINE_LENGTH_BEFORE_BODIES + (ibody) * METADATA_NR_BODY_PARAMS;
    int icol_zoff = (baseMLO->mymodel.nr_bodies == 1) ? METADATA_ZOFF : 5 + METADATA_LINE_LENGTH_BEFORE_BODIES + (ibody) * METADATA_NR_BODY_PARAMS;

    RFLOAT old_rot = DIRECT_A2D_ELEM(baseMLO->exp_metadata, op.metadata_offset, icol_rot);
    DIRECT_A2D_ELEM(baseMLO->exp_metadata, op.metadata_offset, icol_rot) = rot;
    RFLOAT old_tilt = DIRECT_A2D_ELEM(baseMLO->exp_metadata, op.metadata_offset, icol_tilt);
    DIRECT_A2D_ELEM(baseMLO->exp_metadata, op.metadata_offset, icol_tilt) = tilt;
    RFLOAT old_psi = DIRECT_A2D_ELEM(baseMLO->exp_metadata, op.metadata_offset, icol_psi);
    DIRECT_A2D_ELEM(baseMLO->exp_metadata, op.metadata_offset, icol_psi) = psi;

    int shiftdim = (accMLO->shiftsIs3D) ? 3 : 2 ;
    Matrix1D<RFLOAT> shifts(shiftdim);

    XX(shifts) = XX(op.old_offset) + oversampled_translations_x[op.max_index.iovertrans];
    YY(shifts) = YY(op.old_offset) + oversampled_translations_y[op.max_index.iovertrans];
    if (accMLO->shiftsIs3D)
    {
        ZZ(shifts) = ZZ(op.old_offset) + oversampled_translations_z[op.max_index.iovertrans];
    }

    // Use oldpsi-angle to rotate back the XX(exp_old_offset[img_id]) + oversampled_translations_x[iover_trans] and
    if ( (baseMLO->do_helical_refine) && (! baseMLO->ignore_helical_symmetry) )
        transformCartesianAndHelicalCoords(shifts, shifts, old_rot, old_tilt, old_psi, HELICAL_TO_CART_COORDS);

    DIRECT_A2D_ELEM(baseMLO->exp_metadata, op.metadata_offset, icol_xoff) = XX(shifts);
    DIRECT_A2D_ELEM(baseMLO->exp_metadata, op.metadata_offset, icol_yoff) = YY(shifts);
    if (accMLO->shiftsIs3D)
        DIRECT_A2D_ELEM(baseMLO->exp_metadata, op.metadata_offset, icol_zoff) = ZZ(shifts);

    if (ibody == 0)
    {
        DIRECT_A2D_ELEM(baseMLO->exp_metadata, op.metadata_offset, METADATA_CLASS) = (RFLOAT)op.max_index.iclass + 1;
        RFLOAT pmax = op.max_weight/op.sum_weight;
        if(pmax>1) //maximum normalised probability weight is (unreasonably) larger than unity
        {
            std::cerr << " op.max_weight= " << op.max_weight << " op.sum_weight= " << op.sum_weight << std::endl;
            CRITICAL("Relion is finding a normalised probability greater than 1");
        }
        DIRECT_A2D_ELEM(baseMLO->exp_metadata, op.metadata_offset, METADATA_PMAX) = pmax;
    }
    CTOC(accMLO->timer,"setMetadata");
	CTOC(accMLO->timer,"collect_data_2");


	/*=======================================================================================
	                                   MAXIMIZATION
	=======================================================================================*/

	if (!baseMLO->do_skip_maximization)
	{
		delete _sws; _sws = new acc_stage_timer::Scope(acc_stage_timer::SW_PREP);
		CTIC(accMLO->timer,"maximization");

        int group_id = baseMLO->mydata.getGroupId(op.part_id);
        bool ctf_premultiplied = baseMLO->mydata.obsModel.getCtfPremultiplied(optics_group);

		long unsigned translation_num((sp.itrans_max - sp.itrans_min + 1) * sp.nr_oversampled_trans);

		size_t trans_x_offset = 0*(size_t)translation_num;
		size_t trans_y_offset = 1*(size_t)translation_num;
		size_t trans_z_offset = 2*(size_t)translation_num;

		AccPtr<XFLOAT> trans_xyz = ptrFactory.make<XFLOAT>((size_t)translation_num*3);
#ifdef _SYCL_ENABLED
		trans_xyz.setStreamAccType(devAcc);
#endif
		trans_xyz.allAlloc();

        for (unsigned long img_id = 0; img_id < sp.nr_images; img_id++)
		{

			/*======================================================
			                     TRANSLATIONS
			======================================================*/

			int j = 0;
			for (long int itrans = 0; itrans < (sp.itrans_max - sp.itrans_min + 1); itrans++)
			{
				//TODO Called multiple time to generate same list, reuse the same list
				baseMLO->sampling.getTranslationsInPixel(itrans + i95TransBase(baseMLO, sp), baseMLO->adaptive_oversampling, my_pixel_size,
						oversampled_translations_x, oversampled_translations_y, oversampled_translations_z,
						(baseMLO->do_helical_refine) && (! baseMLO->ignore_helical_symmetry));

				for (long int iover_trans = 0; iover_trans < oversampled_translations_x.size(); iover_trans++)
				{
					RFLOAT xshift(0.), yshift(0.), zshift(0.);

					xshift = oversampled_translations_x[iover_trans];
					yshift = oversampled_translations_y[iover_trans];
					if (accMLO->shiftsIs3D)
						zshift = oversampled_translations_z[iover_trans];

                    if (op.is_tomo)
                    {
                        // op.old_offset was not yet applied for subtomos!
                        // For helices: op.old_offset is in HELICAL COORDS, not CART_COORDS!
                        xshift += XX(op.old_offset);
                        yshift += YY(op.old_offset);
                        zshift += ZZ(op.old_offset);
                    }

					if ( (baseMLO->do_helical_refine) && (! baseMLO->ignore_helical_symmetry) )
					{
						RFLOAT rot_deg = DIRECT_A2D_ELEM(baseMLO->exp_metadata, op.metadata_offset, METADATA_ROT);
						RFLOAT tilt_deg = DIRECT_A2D_ELEM(baseMLO->exp_metadata, op.metadata_offset, METADATA_TILT);
						RFLOAT psi_deg = DIRECT_A2D_ELEM(baseMLO->exp_metadata, op.metadata_offset, METADATA_PSI);
						transformCartesianAndHelicalCoords(xshift, yshift, zshift, xshift, yshift, zshift, rot_deg, tilt_deg, psi_deg,
                                                           (accMLO->shiftsIs3D) ? (3) : (2), HELICAL_TO_CART_COORDS);
					}

                    if (op.is_tomo)
                    {
                        baseMLO->mydata.getTranslationInTiltSeries(op.part_id, img_id,
                                                                   xshift, yshift, zshift,
                                                                   xshift, yshift, zshift);
                    }

                    trans_xyz[trans_x_offset+j] = -2 * PI * xshift / (double)baseMLO->image_full_size[optics_group];
					trans_xyz[trans_y_offset+j] = -2 * PI * yshift / (double)baseMLO->image_full_size[optics_group];
					trans_xyz[trans_z_offset+j] = -2 * PI * zshift / (double)baseMLO->image_full_size[optics_group];
					j ++;
				}
			}

			trans_xyz.cpToDevice();


			/*======================================================
			                     IMAGES
			======================================================*/

			CUSTOM_ALLOCATOR_REGION_NAME("TRANS_3");

			CTIC(accMLO->timer,"translation_3");

#ifdef _CUDA_ENABLED
			// H7-S10: Fimgs/ctfs/Minvsigma2s built on the device when s10minv != NULL; host arrays only for the fallback
			// or the check mode (storeWeightedSums has already set the DC term of op.local_Minvsigma2: kind 1)
			h7s10::ParticleData *s10pd = h7s10::get(op.s10);
			const int s10np = baseMLO->image_current_size[optics_group], s10nph = s10np / 2 + 1;
			XFLOAT *s10minv = (s10pd != NULL && s10pd->ready() && img_id == 0 && baseMLO->do_map &&
					s10np <= s10pd->cy && s10nph <= s10pd->cx) ?
					h7s10Minv(accMLO, op, optics_group, (size_t) s10np * s10nph, 1, ptrFactory) : NULL;
			const bool s10host = (s10minv == NULL) || h7s10::checking();
			if (s10host)
				h7s10EnsureHost(op);
#else
			const bool s10host = true;
#endif
			MultidimArray<Complex > Fimg, Fimg_nonmask;
			unsigned long image_size;
			if (s10host)
			{
			windowFourierTransform(op.Fimg[img_id], Fimg, baseMLO->image_current_size[optics_group]); //TODO PO isen't this already done in getFourierTransformsAndCtfs?
			windowFourierTransform(op.Fimg_nomask[img_id], Fimg_nonmask, baseMLO->image_current_size[optics_group]);
			image_size = Fimg.nzyxdim;
			}
#ifdef _CUDA_ENABLED
			else
				image_size = (unsigned long) s10np * s10nph;
#endif

			size_t re_offset = 0*(size_t)image_size;
			size_t im_offset = 1*(size_t)image_size;
			size_t re_nomask_offset = 2*(size_t)image_size;
			size_t im_nomask_offset = 3*(size_t)image_size;

			AccPtr<XFLOAT> Fimgs = ptrFactory.make<XFLOAT>(4*(size_t)image_size);
#ifdef _SYCL_ENABLED
			Fimgs.setStreamAccType(devAcc);
#endif
			Fimgs.allAlloc();

			for (unsigned long i = 0; s10host && i < image_size; i ++)
			{
				Fimgs[re_offset+i] = Fimg.data[i].real;
				Fimgs[im_offset+i] = Fimg.data[i].imag;
				Fimgs[re_nomask_offset+i] = Fimg_nonmask.data[i].real;
				Fimgs[im_nomask_offset+i] = Fimg_nonmask.data[i].imag;
			}

#ifdef _CUDA_ENABLED
			if (s10minv == NULL)   // H7-S10: otherwise device-built below
#endif
			Fimgs.cpToDevice();

			CTOC(accMLO->timer,"translation_3");


			/*======================================================
			                       SCALE
			======================================================*/

			XFLOAT part_scale(1.);

			if (baseMLO->do_scale_correction)
			{
				part_scale = baseMLO->mymodel.scale_correction[group_id];
				if (part_scale > 10000.)
				{
					std::cerr << " rlnMicrographScaleCorrection= " << part_scale << " group= " << group_id + 1 << std::endl;
					CRITICAL(ERRHIGHSCALE);
				}
				else if (part_scale < 0.001)
				{
					if (!have_warned_small_scale)
					{
						std::cout << " WARNING: ignoring group " << group_id + 1 << " with very small or negative scale (" << part_scale <<
								"); Use larger groups for more stable scale estimates." << std::endl;
						have_warned_small_scale = true;
					}
					part_scale = 0.001;
				}
			}

			AccPtr<XFLOAT> ctfs = ptrFactory.make<XFLOAT>((size_t)image_size);
#ifdef _SYCL_ENABLED
			ctfs.setStreamAccType(devAcc);
#endif
			ctfs.allAlloc();

			if (baseMLO->do_ctf_correction)
			{
				for (unsigned long i = 0; s10host && i < image_size; i++)
					ctfs[i] = (XFLOAT) op.local_Fctf[img_id].data[i] * part_scale;
			}
			else //TODO should be handled by memset
			{
				for (unsigned long i = 0; s10host && i < image_size; i++)
					ctfs[i] = part_scale;
			}

#ifdef _CUDA_ENABLED
			if (s10minv == NULL)   // H7-S10: otherwise device-built below
#endif
			ctfs.cpToDevice();

			/*======================================================
			                       MINVSIGMA
			======================================================*/

			AccPtr<XFLOAT> Minvsigma2s = ptrFactory.make<XFLOAT>((size_t)image_size);
#ifdef _SYCL_ENABLED
			Minvsigma2s.setStreamAccType(devAcc);
#endif
			Minvsigma2s.allAlloc();

			if (baseMLO->do_map)
				for (unsigned long i = 0; s10host && i < image_size; i++)
					Minvsigma2s[i] = op.local_Minvsigma2.data[i];
			else
				for (unsigned long i = 0; s10host && i < image_size; i++)
					Minvsigma2s[i] = 1;

#ifdef _CUDA_ENABLED
			if (s10minv != NULL)
			{
				const bool identity = (s10np == s10pd->cy && s10nph == s10pd->cx);
				h7s10::cuda_kernel_s10_sws<<<(int) ((image_size + 255) / 256), 256, 0, Fimgs.getStream()>>>(
						(const float2 *) ~(*s10pd->fimg), (const float2 *) ~(*s10pd->fimgNomask), ~(*s10pd->fctf),
						~Fimgs, ~ctfs, s10np, s10nph, s10pd->cy, s10pd->cx, identity ? 1 : 0,
						baseMLO->do_ctf_correction ? 1 : 0, part_scale);
				LAUNCH_PRIVATE_ERROR(cudaGetLastError(), accMLO->errorStatus);
				HANDLE_ERROR(cudaMemcpyAsync(~Minvsigma2s, s10minv, image_size * sizeof(XFLOAT), cudaMemcpyDeviceToDevice, Minvsigma2s.getStream()));
				if (h7s10::checking())
				{
					h7s10::checkEqual(~Fimgs, Fimgs.getHostPtr(), 4 * image_size, Fimgs.getStream(), "sws Fimgs", (long) op.part_id);
					h7s10::checkEqual(~ctfs, ctfs.getHostPtr(), image_size, ctfs.getStream(), "sws ctfs", (long) op.part_id);
					h7s10::checkEqual(~Minvsigma2s, Minvsigma2s.getHostPtr(), image_size, Minvsigma2s.getStream(), "sws Minvsigma2s", (long) op.part_id);
				}
			}
			else
				Minvsigma2s.cpToDevice();
#else
			Minvsigma2s.cpToDevice();
#endif

			/*======================================================
			                      CLASS LOOP
			======================================================*/

			CUSTOM_ALLOCATOR_REGION_NAME("wdiff2s");

			size_t wdiff2s_buf = (size_t)(baseMLO->mymodel.nr_classes*image_size)*2+(size_t)image_size;
#ifdef _CUDA_ENABLED
			// Q5b slice 2: two extra XFLOATs carry the device min_diff2 (8 bytes) in the same readback as wdiff2s.
			const size_t wdiff2s_md2 = wdiff2s_buf;
			const bool md2_in_wdiff2s = scalarBatchEnabled() && sizeof(double) == 2 * sizeof(XFLOAT);
			if (md2_in_wdiff2s) wdiff2s_buf += 2;
#endif
			size_t AA_offset =  0*(size_t)(baseMLO->mymodel.nr_classes*image_size);
			size_t XA_offset =  1*(size_t)(baseMLO->mymodel.nr_classes*image_size);
			size_t sum_offset = 2*(size_t)(baseMLO->mymodel.nr_classes*image_size);

			AccPtr<XFLOAT> wdiff2s    = ptrFactory.make<XFLOAT>(wdiff2s_buf);
#ifdef _SYCL_ENABLED
			wdiff2s.setStreamAccType(devAcc);
#endif
#ifdef _CUDA_ENABLED
			// H14-S2 (src/acc/cuda/h14_wdiff.cuh): per-shell sums on the device instead of downloading wdiff2s
			h14::ShellMap *h14sm = (h14::wdiffMode() != 0) ?
					h14::shellMap(accMLO->h14shells, optics_group, MULTIDIM_ARRAY(baseMLO->Mresol_fine[optics_group]),
							(size_t) MULTIDIM_SIZE(baseMLO->Mresol_fine[optics_group]), image_size, ptrFactory) : NULL;
			if (h14sm != NULL && h14::wdiffMode() != 2)
				wdiff2s.accAlloc();
			else
#endif
			wdiff2s.allAlloc();
			wdiff2s.accInit(0);

			unsigned long AAXA_pos=0;

			CUSTOM_ALLOCATOR_REGION_NAME("BP_data");

			// Loop from iclass_min to iclass_max to deal with seed generation in first iteration
			AccPtr<XFLOAT> sorted_weights = ptrFactory.make<XFLOAT>((size_t)(ProjectionData.orientationNumAllClasses * translation_num));
#ifdef _SYCL_ENABLED
			sorted_weights.setStreamAccType(devAcc);
#endif
			sorted_weights.allAlloc();
			std::vector<AccPtr<XFLOAT> > eulers(baseMLO->mymodel.nr_classes, ptrFactory.make<XFLOAT>());

			unsigned long classPos = 0;
			delete _sws; _sws = new acc_stage_timer::Scope(acc_stage_timer::SW_MAP);
		#ifdef _HIP_ENABLED
            for (unsigned long exp_iclass = sp.iclass_min; exp_iclass <= sp.iclass_max; exp_iclass++)
				DEBUG_HANDLE_ERROR(hipStreamSynchronize(accMLO->classStreams[exp_iclass]));
			DEBUG_HANDLE_ERROR(hipStreamSynchronize(hipStreamPerThread));
        #elif _CUDA_ENABLED
		#elif _SYCL_ENABLED
			if (accMLO->useStream())
				for (unsigned long exp_iclass = sp.iclass_min; exp_iclass <= sp.iclass_max; exp_iclass++)
					(accMLO->classStreams[exp_iclass])->waitAll();
			devAcc->waitAll();
		#endif

			for (unsigned long iclass = sp.iclass_min; iclass <= sp.iclass_max; iclass++)
			{
				if((baseMLO->mymodel.pdf_class[iclass] == 0.) || (ProjectionData.class_entries[iclass] == 0))
					continue;

				// Use the constructed mask to construct a partial class-specific input
				IndexedDataArray thisClassFinePassWeights(FinePassWeights,FPCMasks[iclass]);

				CTIC(accMLO->timer,"thisClassProjectionSetupCoarse");
				// use "slice" constructor with class-specific parameters to retrieve a temporary ProjectionParams with data for this class
				ProjectionParams thisClassProjectionData(	ProjectionData,
															ProjectionData.class_idx[iclass],
															ProjectionData.class_idx[iclass]+ProjectionData.class_entries[iclass]);

				thisClassProjectionData.orientation_num[0] = ProjectionData.orientation_num[iclass];
				CTOC(accMLO->timer,"thisClassProjectionSetupCoarse");

				long unsigned orientation_num(thisClassProjectionData.orientation_num[0]);

				/*======================================================
									PROJECTIONS
				======================================================*/


				Matrix2D<RFLOAT> MBL, MBR;

				if (baseMLO->mymodel.nr_bodies > 1)
				{
					Matrix2D<RFLOAT> Aori;
					RFLOAT rot_ori = DIRECT_A2D_ELEM(baseMLO->exp_metadata, op.metadata_offset, METADATA_ROT);
					RFLOAT tilt_ori = DIRECT_A2D_ELEM(baseMLO->exp_metadata, op.metadata_offset, METADATA_TILT);
					RFLOAT psi_ori = DIRECT_A2D_ELEM(baseMLO->exp_metadata, op.metadata_offset, METADATA_PSI);
					Euler_angles2matrix(rot_ori, tilt_ori, psi_ori, Aori, false);

					MBL = Aori * (baseMLO->mymodel.orient_bodies[ibody]).transpose() * baseMLO->A_rot90;
					MBR = baseMLO->mymodel.orient_bodies[ibody];
				}

				eulers[iclass].setSize(orientation_num * 9);
				eulers[iclass].setStream(accMLO->classStreams[iclass]);
#ifdef _SYCL_ENABLED
				eulers[iclass].setAccType(accSYCL);
#endif
				eulers[iclass].hostAlloc();

				CTIC(accMLO->timer,"generateEulerMatricesProjector");

				Matrix2D<RFLOAT> mag;
                if (op.is_tomo)
                {
                    mag = baseMLO->mydata.getRotationMatrix(op.part_id, img_id);
                }
                else
                {
                    mag.initIdentity(3);
                }
				mag = baseMLO->mydata.obsModel.applyAnisoMag(mag, optics_group);
				mag = baseMLO->mydata.obsModel.applyScaleDifference(mag, optics_group, baseMLO->mymodel.ori_size, baseMLO->mymodel.pixel_size);
				if (!mag.isIdentity())
				{
					if (MBL.mdimx == 3 && MBL.mdimx ==3) MBL = mag * MBL;
					else MBL = mag;
				}

				generateEulerMatrices(
						thisClassProjectionData,
						&eulers[iclass][0],
						true,
						MBL,
						MBR);

				eulers[iclass].deviceAlloc();
				eulers[iclass].cpToDevice();

				CTOC(accMLO->timer,"generateEulerMatricesProjector");

				/*======================================================
									 MAP WEIGHTS
				======================================================*/

				CTIC(accMLO->timer,"pre_wavg_map");

				for (long unsigned i = 0; i < orientation_num*translation_num; i++)
					sorted_weights[classPos+i] = std::numeric_limits<XFLOAT>::lowest();

				for (long unsigned i = 0; i < thisClassFinePassWeights.weights.getSize(); i++)
					sorted_weights[classPos+(thisClassFinePassWeights.rot_idx[i]) * translation_num + thisClassFinePassWeights.trans_idx[i] ]
									= thisClassFinePassWeights.weights[i];

				classPos+=orientation_num*translation_num;
				CTOC(accMLO->timer,"pre_wavg_map");
			}
			sorted_weights.cpToDevice();
			delete _sws; _sws = new acc_stage_timer::Scope(acc_stage_timer::SW_GPU);

#if defined(_CUDA_ENABLED) && !defined(ACC_DOUBLE_PRECISION)
			// I86-S2: translated-image tables for the wavg and BP8 pair loops (cuda_kernels/i86_shift_table.cuh), built
			// on the per-thread stream before the fork, used through i86tab::ctx() by the launches below, freed with this
			// image's other buffers after the join and synchronisation. Built when every translation is reused on
			// average at least four times by the significant pairs, within RELION_I86_TAB_MAXMB.
			AccPtr<XFLOAT> i86tab_buf = ptrFactory.make<XFLOAT>();
			unsigned long long *i86chk = nullptr;
			i86tab::ctx() = i86tab::Ctx();
			if (i86tab::mode() != 0 && accMLO->refIs3D && !accMLO->dataIs3D && !baseMLO->do_grad && image_size > 0)
			{
				const size_t nw = (size_t)ProjectionData.orientationNumAllClasses * translation_num;
				const XFLOAT sigw = (XFLOAT) op.significant_weight;
				size_t pairs = 0;
				for (size_t i = 0; i < nw; i++)
					pairs += (sorted_weights[i] >= sigw);
				// wavg table: T within the shared-memory limit of its consumer (else no consumer, no tables);
				// back-projection table only when BP8 can take the call (T <= BP8_CAP_PAIRS, I88)
				const bool wavg_fits = i86tab::wavgTabFits(translation_num);
				// slice 6: with the BP8 column the bp table is not needed (still built in check mode, as the reference)
				const bool bp_col = i86tab::bp8Col() != 0 && translation_num <= i86tab::kBp8MaxT && i86tab::bp8ColFits(translation_num);
				const bool bp_tab = translation_num <= i86tab::kBp8MaxT && (!bp_col || i86tab::mode() == 2);
				const size_t tab_floats = (size_t)(bp_tab ? 4 : 2) * translation_num * image_size;   // one or two complex tables
				// the wavg mapping depends on the projector's maxR (min of model and image radius): take it from the
				// projector the wavg launches use (multi-body: this body's; otherwise the first active class's)
				long iproj0 = -1;
				for (unsigned long iclass = sp.iclass_min; iclass <= sp.iclass_max && iproj0 < 0; iclass++)
					if (!((baseMLO->mymodel.pdf_class[iclass] == 0.) || (ProjectionData.class_entries[iclass] == 0)))
						iproj0 = (baseMLO->mymodel.nr_bodies > 1) ? ibody : (long)iclass;
				if (iproj0 >= 0 && wavg_fits && pairs >= (size_t)4 * translation_num && tab_floats * sizeof(XFLOAT) <= i86tab::maxBytes())
				{
					AccProjectorKernel pk0 = AccProjectorKernel::makeKernel(accMLO->bundle->projectors[iproj0],
							op.local_Minvsigma2.xdim, op.local_Minvsigma2.ydim, op.local_Minvsigma2.zdim,
							op.local_Minvsigma2.xdim - 1);
					i86tab_buf.setSize(tab_floats);
					i86tab_buf.deviceAlloc();
					float2 *tab_w = (float2 *) ~i86tab_buf;
					float2 *tab_b = tab_w + (size_t)translation_num * image_size;
					const dim3 tg((unsigned)((image_size + 127) / 128), (unsigned)translation_num);
					i86tab::cuda_kernel_i86_shift_table<1><<<tg, 128, 0, cudaStreamPerThread>>>(
							&(~Fimgs)[re_offset], &(~Fimgs)[im_offset],
							&(~trans_xyz)[trans_x_offset], &(~trans_xyz)[trans_y_offset], tab_w, (unsigned)image_size,
							(unsigned)pk0.imgX, (unsigned)pk0.imgY, pk0.maxR);
					if (bp_tab)
						i86tab::cuda_kernel_i86_shift_table<0><<<tg, 128, 0, cudaStreamPerThread>>>(
								&(~Fimgs)[re_nomask_offset], &(~Fimgs)[im_nomask_offset],
								&(~trans_xyz)[trans_x_offset], &(~trans_xyz)[trans_y_offset], tab_b, (unsigned)image_size,
								(unsigned)op.local_Minvsigma2.xdim, (unsigned)op.local_Minvsigma2.ydim, 0);
					LAUNCH_HANDLE_ERROR(cudaGetLastError());
					i86tab::Ctx &tc = i86tab::ctx();
					tc.wavg = tab_w;
					tc.bp = bp_tab ? tab_b : nullptr;
					tc.bp_col = bp_col;
					tc.src_wavg = &(~Fimgs)[re_offset];
					tc.src_bp = &(~Fimgs)[re_nomask_offset];
					tc.trans_x = &(~trans_xyz)[trans_x_offset];
					tc.wavg_imgX = pk0.imgX;
					tc.wavg_imgY = pk0.imgY;
					tc.wavg_maxR = pk0.maxR;
					tc.T = translation_num;
					tc.np = image_size;
					if (i86tab::mode() == 2)
						tc.chk = i86chk = i86tab::chkBuffer();
					i86tab::totals().images++;
				}
				else
					i86tab::totals().skipped++;
			}
#endif

			// These syncs are necessary (for multiple ranks on the same GPU), and (assumed) low-cost.
		#ifdef _HIP_ENABLED
            for (unsigned long iclass = sp.iclass_min; iclass <= sp.iclass_max; iclass++)
				DEBUG_HANDLE_ERROR(hipStreamSynchronize(accMLO->classStreams[iclass]));
			DEBUG_HANDLE_ERROR(hipStreamSynchronize(hipStreamPerThread));
        #elif _CUDA_ENABLED
			accMLO->forkToClassStreams(sp.iclass_min, sp.iclass_max);
		#elif _SYCL_ENABLED
			if (accMLO->useStream())
				for (unsigned long iclass = sp.iclass_min; iclass <= sp.iclass_max; iclass++)
					(accMLO->classStreams[iclass])->waitAll();
			devAcc->waitAll();
		#endif

			// I93-P1: the pixels whose weighted sums storeWeightedSums reads (Mresol_fine > -1), nullptr = all
			const unsigned *wavg_act = nullptr;
			unsigned wavg_act_n = 0;
#ifdef _CUDA_ENABLED
			if (!accMLO->dataIs3D && (size_t) baseMLO->Mresol_fine[optics_group].nzyxdim == (size_t) image_size)
			{
				const i93act::List *al = i93act::wavgList(baseMLO->Mresol_fine[optics_group].data, (size_t) image_size,
						(size_t) baseMLO->Mresol_fine[optics_group].xdim);
				if (al != nullptr)
				{
					wavg_act = al->d;
					wavg_act_n = (unsigned) al->n;
				}
			}
#endif

			classPos = 0;
			for (unsigned long iclass = sp.iclass_min; iclass <= sp.iclass_max; iclass++)
			{
				int iproj;
				if (baseMLO->mymodel.nr_bodies > 1) iproj = ibody;
				else                                iproj = iclass;

				if((baseMLO->mymodel.pdf_class[iclass] == 0.) || (ProjectionData.class_entries[iclass] == 0))
					continue;
				/*======================================================
									 KERNEL CALL
				======================================================*/

				long unsigned orientation_num(ProjectionData.orientation_num[iclass]);

				AccProjectorKernel projKernel = AccProjectorKernel::makeKernel(
						accMLO->bundle->projectors[iproj],
						op.local_Minvsigma2.xdim,
						op.local_Minvsigma2.ydim,
						op.local_Minvsigma2.zdim,
						op.local_Minvsigma2.xdim-1);

				runWavgKernel(
						projKernel,
						~eulers[iclass],
						&(~Fimgs)[re_offset], //~Fimgs_real,
						&(~Fimgs)[im_offset], //~Fimgs_imag,
						&(~trans_xyz)[trans_x_offset], //~trans_x,
						&(~trans_xyz)[trans_y_offset], //~trans_y,
						&(~trans_xyz)[trans_z_offset], //~trans_z,
						&(~sorted_weights)[classPos],
						~ctfs,
						&(~wdiff2s)[sum_offset],
						&(~wdiff2s)[AA_offset+AAXA_pos],
						&(~wdiff2s)[XA_offset+AAXA_pos],
						op,
						orientation_num,
						translation_num,
						image_size,
						img_id,
						group_id,
						iclass,
						part_scale,
						baseMLO->refs_are_ctf_corrected,
						ctf_premultiplied,
						accMLO->dataIs3D,
						accMLO->classStreams[iclass],
						wavg_act, wavg_act_n);

				AAXA_pos += image_size;
				classPos += orientation_num*translation_num;
			}

			/*======================================================
								      SOM
			======================================================*/

			int nr_classes = baseMLO->mymodel.nr_classes;
			std::vector<RFLOAT> class_sum_weight(nr_classes, baseMLO->is_som_iter ? 0 : op.sum_weight);

			if (baseMLO->is_som_iter)
			{
				std::vector<unsigned> s = SomGraph::arg_sort(op.sum_weight_class, false);
				unsigned bpu = s[0];
				unsigned sbpu = s[1];

				baseMLO->wsum_model.som.add_edge_activity(bpu, sbpu);

				class_sum_weight[bpu] = op.sum_weight_class[bpu];
				thr_wsum_pdf_class[bpu] += 1;
				baseMLO->wsum_model.som.add_node_activity(bpu);
				baseMLO->mymodel.som.add_node_age(bpu);

				std::vector<std::pair<unsigned, float> > weights = baseMLO->mymodel.som.get_neighbours(bpu);

				for (int i = 0; i < weights.size(); i++) {
					unsigned idx = weights[i].first;
					float w = weights[i].second * baseMLO->som_neighbour_pull;
					class_sum_weight[idx] = op.sum_weight_class[idx] / w;
					thr_wsum_pdf_class[idx] += w;
					baseMLO->wsum_model.som.add_node_activity(idx, w);
					baseMLO->mymodel.som.add_node_age(idx, w);
				}
			}

			/*======================================================
								BACKPROJECTION
			======================================================*/

			classPos = 0;
			for (unsigned long iclass = sp.iclass_min; iclass <= sp.iclass_max; iclass++)
			{

				int iproj;
				if (baseMLO->mymodel.nr_bodies > 1) iproj = ibody;
				else                                iproj = iclass;

				if((baseMLO->mymodel.pdf_class[iclass] == 0.) || (ProjectionData.class_entries[iclass] == 0))
					continue;

				if ( baseMLO->is_som_iter && class_sum_weight[iclass] == 0)
					continue;

				long unsigned orientation_num(ProjectionData.orientation_num[iclass]);

				AccProjectorKernel projKernel = AccProjectorKernel::makeKernel(
						accMLO->bundle->projectors[iproj],
						op.local_Minvsigma2.xdim,
						op.local_Minvsigma2.ydim,
						op.local_Minvsigma2.zdim,
						op.local_Minvsigma2.xdim - 1);

	#ifdef TIMING
				if (op.part_id == baseMLO->exp_my_first_part_id)
					baseMLO->timer.tic(baseMLO->TIMING_WSUM_BACKPROJ);
	#endif

				// If doing pseudo gold standard select random half-model
				int iproj_offset = 0;
				if (baseMLO->grad_pseudo_halfsets)
					// Backproject every other particle into separate volumes
					iproj_offset = (op.part_id % 2) * baseMLO->mymodel.nr_classes;

				CTIC(accMLO->timer,"backproject");
				runBackProjectKernel(
					accMLO->bundle->backprojectors[iproj + iproj_offset],
					projKernel,
					&(~Fimgs)[re_nomask_offset], //~Fimgs_nomask_real,
					&(~Fimgs)[im_nomask_offset], //~Fimgs_nomask_imag,
					&(~trans_xyz)[trans_x_offset], //~trans_x,
					&(~trans_xyz)[trans_y_offset], //~trans_y,
					&(~trans_xyz)[trans_z_offset], //~trans_z,
					&(~sorted_weights)[classPos],
					~Minvsigma2s,
					~ctfs,
					translation_num,
					(XFLOAT) op.significant_weight,
					(XFLOAT) (baseMLO->is_som_iter ? class_sum_weight[iclass] : op.sum_weight),
					~eulers[iclass],
					op.local_Minvsigma2.xdim,
					op.local_Minvsigma2.ydim,
					op.local_Minvsigma2.zdim,
					orientation_num,
					accMLO->dataIs3D,
					(baseMLO->do_grad),
					ctf_premultiplied,
					accMLO->classStreams[iclass],
#ifdef _CUDA_ENABLED
					accMLO->bundle->compute_capability_major
#else
					0
#endif
					);

				CTOC(accMLO->timer,"backproject");

	#ifdef TIMING
				if (op.part_id == baseMLO->exp_my_first_part_id)
					baseMLO->timer.toc(baseMLO->TIMING_WSUM_BACKPROJ);
	#endif

				//Update indices
				AAXA_pos += image_size;
				classPos += orientation_num*translation_num;

			} // end loop iclass
#if defined(_CUDA_ENABLED) && !defined(ACC_DOUBLE_PRECISION)
			i86tab::ctx() = i86tab::Ctx();   // I86-S2: launches done; the tables stay allocated until this image's sync
#endif

			CUSTOM_ALLOCATOR_REGION_NAME("UNSET");

	#ifdef _HIP_ENABLED
            // NOTE: We've never seen that this sync is necessary, but it is needed in principle, and
			// its absence in other parts of the code has caused issues. It is also very low-cost.
			for (unsigned long exp_iclass = sp.iclass_min; exp_iclass <= sp.iclass_max; exp_iclass++)
				DEBUG_HANDLE_ERROR(hipStreamSynchronize(accMLO->classStreams[exp_iclass]));
			DEBUG_HANDLE_ERROR(hipStreamSynchronize(hipStreamPerThread));

			wdiff2s.cpToHost();
			DEBUG_HANDLE_ERROR(hipStreamSynchronize(hipStreamPerThread));
    #elif _CUDA_ENABLED
			accMLO->joinFromClassStreams(sp.iclass_min, sp.iclass_max);

			// H14-S2: per-shell sums (active classes' AA, XA, then the summed difference), plus min_diff2 at the end
			int h14_nact = 0;
			AccPtr<double> h14res = ptrFactory.make<double>();
			if (h14sm != NULL)
			{
				for (unsigned long exp_iclass = sp.iclass_min; exp_iclass <= sp.iclass_max; exp_iclass++)
					if (!((baseMLO->mymodel.pdf_class[exp_iclass] == 0.) || (ProjectionData.class_entries[exp_iclass] == 0)))
						h14_nact++;
				const int nq = 2 * h14_nact + 1, nsh = h14sm->nshells;
				h14res.setSize((size_t) nq * nsh + 1);
				h14res.allAlloc();
				if (nsh > 0)
				{
					dim3 g((nsh + 3) / 4, nq);
					h14::cuda_kernel_h14_shell_sums<<<g, 128, 0, cudaStreamPerThread>>>(
							~wdiff2s, image_size, AA_offset, XA_offset, sum_offset, h14_nact,
							~(*h14sm->perm), ~(*h14sm->start), nsh, (double) sp.nr_images, ~h14res);
					LAUNCH_PRIVATE_ERROR(cudaGetLastError(), accMLO->errorStatus);
				}
				if (md2_in_wdiff2s)
					DEBUG_HANDLE_ERROR(cudaMemcpyAsync(&(~h14res)[(size_t) nq * nsh], &(accMLO->devScalars->min_diff2), sizeof(double),
							cudaMemcpyDeviceToDevice, cudaStreamPerThread));
				DEBUG_HANDLE_ERROR(cudaMemcpyAsync(h14res.getHostPtr(), ~h14res, h14res.getSize() * sizeof(double),
						cudaMemcpyDeviceToHost, cudaStreamPerThread));
				if (h14::wdiffMode() == 2)
					DEBUG_HANDLE_ERROR(cudaMemcpyAsync(wdiff2s.getHostPtr(), ~wdiff2s, wdiff2s.getSize() * sizeof(XFLOAT),
							cudaMemcpyDeviceToHost, cudaStreamPerThread));
				DEBUG_HANDLE_ERROR(cudaStreamSynchronize(cudaStreamPerThread));
				if (md2_in_wdiff2s)
					op.min_diff2 = h14res[(size_t) nq * nsh];
				else
					DEBUG_HANDLE_ERROR(h7s7::d2h(&op.min_diff2, &(accMLO->devScalars->min_diff2), sizeof(double), cudaStreamPerThread));   // H7-S7
			}
			else if (md2_in_wdiff2s)
			{
				DEBUG_HANDLE_ERROR(cudaMemcpyAsync(&(~wdiff2s)[wdiff2s_md2], &(accMLO->devScalars->min_diff2), sizeof(double),
						cudaMemcpyDeviceToDevice, cudaStreamPerThread));
				wdiff2s.cpToHost();
				DEBUG_HANDLE_ERROR(cudaStreamSynchronize(cudaStreamPerThread));
				std::memcpy(&op.min_diff2, &wdiff2s[wdiff2s_md2], sizeof(double));
			}
			else
			{
			wdiff2s.cpToHost();
			DEBUG_HANDLE_ERROR(cudaStreamSynchronize(cudaStreamPerThread));
			// Q5-4: fetch device-resident min_diff2 for the dLL computation below
			DEBUG_HANDLE_ERROR(h7s7::d2h(&op.min_diff2, &(accMLO->devScalars->min_diff2), sizeof(double), cudaStreamPerThread));   // H7-S7
			}
#ifndef ACC_DOUBLE_PRECISION
			if (i86chk != nullptr)
				i86tab::collect(i86chk);   // I86-S2 check mode: the consumers completed (synchronised above)
#endif
	#elif _SYCL_ENABLED
			if (accMLO->useStream())
				for (unsigned long exp_iclass = sp.iclass_min; exp_iclass <= sp.iclass_max; exp_iclass++)
					(accMLO->classStreams[exp_iclass])->waitAll();
			devAcc->waitAll();

			wdiff2s.cpToHost();
			wdiff2s.streamSync();
	#endif

			AAXA_pos=0;
			delete _sws; _sws = new acc_stage_timer::Scope(acc_stage_timer::SW_POST);

#ifdef _CUDA_ENABLED
			if (h14sm != NULL && h14::wdiffMode() != 2)
			{
				// H14-S2: add the device per-shell sums (same masks as the pixel loops below)
				const int nsh = h14sm->nshells;
				int q = 0;
				for (unsigned long exp_iclass = sp.iclass_min; exp_iclass <= sp.iclass_max; exp_iclass++)
				{
					if((baseMLO->mymodel.pdf_class[exp_iclass] == 0.) || (ProjectionData.class_entries[exp_iclass] == 0))
						continue;
					if (baseMLO->do_scale_correction)
						for (int ires = 0; ires < nsh; ires++)
							if (DIRECT_A1D_ELEM(baseMLO->mymodel.data_vs_prior_class[exp_iclass], ires) > 3.)
							{
								exp_wsum_scale_correction_AA += h14res[(size_t) q * nsh + ires];
								exp_wsum_scale_correction_XA += h14res[(size_t) (h14_nact + q) * nsh + ires];
							}
					q++;
				}
				const double *s = &h14res[(size_t) 2 * h14_nact * nsh];
				for (int ires = 0; ires < nsh; ires++)
				{
					thr_wsum_sigma2_noise.data[ires] += s[ires];
					exp_wsum_norm_correction += s[ires];
				}
			}
			else
			{
			// H14-S2 check mode: host sums per shell next to the original accumulation
			const bool h14chk = (h14sm != NULL);
			const int h14nsh = h14chk ? h14sm->nshells : 0;
			std::vector<double> h14hs(h14chk ? (size_t) (2 * h14_nact + 1) * h14nsh : 0, 0.), h14ha(h14hs.size(), 0.);
			int h14q = 0;
#endif
			for (unsigned long exp_iclass = sp.iclass_min; exp_iclass <= sp.iclass_max; exp_iclass++)
			{
				if((baseMLO->mymodel.pdf_class[exp_iclass] == 0.) || (ProjectionData.class_entries[exp_iclass] == 0))
					continue;
				for (long int j = 0; j < image_size; j++)
				{
					int ires = DIRECT_MULTIDIM_ELEM(baseMLO->Mresol_fine[optics_group], j);
					if (ires > -1 && baseMLO->do_scale_correction &&
							DIRECT_A1D_ELEM(baseMLO->mymodel.data_vs_prior_class[exp_iclass], ires) > 3.)
					{
						exp_wsum_scale_correction_AA += wdiff2s[AA_offset+AAXA_pos+j];
						exp_wsum_scale_correction_XA += wdiff2s[XA_offset+AAXA_pos+j];
					}
#ifdef _CUDA_ENABLED
					if (h14chk && ires > -1)
					{
						const double a = wdiff2s[AA_offset+AAXA_pos+j], x = wdiff2s[XA_offset+AAXA_pos+j];
						h14hs[(size_t) h14q * h14nsh + ires] += a;
						h14ha[(size_t) h14q * h14nsh + ires] += std::fabs(a);
						h14hs[(size_t) (h14_nact + h14q) * h14nsh + ires] += x;
						h14ha[(size_t) (h14_nact + h14q) * h14nsh + ires] += std::fabs(x);
					}
#endif
				}
				AAXA_pos += image_size;
#ifdef _CUDA_ENABLED
				h14q++;
#endif
			} // end loop iclass

			for (unsigned long j = 0; j < image_size; j++)
			{
				int ires = DIRECT_MULTIDIM_ELEM(baseMLO->Mresol_fine[optics_group], j);
				if (ires > -1)
				{
					// For multiple images, divide by sp.nr_images!
                    thr_wsum_sigma2_noise.data[ires] += (RFLOAT) wdiff2s[sum_offset+j]/(RFLOAT)sp.nr_images;
					exp_wsum_norm_correction += (RFLOAT) wdiff2s[sum_offset+j]/(RFLOAT)sp.nr_images; //TODO could be gpu-reduced
#ifdef _CUDA_ENABLED
					if (h14chk)
					{
						const double v = (RFLOAT) wdiff2s[sum_offset+j]/(RFLOAT)sp.nr_images;
						h14hs[(size_t) 2 * h14_nact * h14nsh + ires] += v;
						h14ha[(size_t) 2 * h14_nact * h14nsh + ires] += std::fabs(v);
					}
#endif
				}
			}
#ifdef _CUDA_ENABLED
			if (h14chk)
			{
				for (size_t k = 0; k < h14hs.size(); k++)
					h14::checkSum(h14res[k], h14hs[k], h14ha[k], "quantity*shell", (long) op.part_id, (int) k);
				h14::checkOk();
			}
			}
#endif

		} // end loop img_id
		CTOC(accMLO->timer,"maximization");

		CTIC(accMLO->timer,"store_post_gpu");

		// Extend norm_correction and sigma2_noise estimation to higher resolutions for all particles
		// Also calculate dLL for each particle and store in metadata
		// loop over all images inside this particle
		RFLOAT thr_avg_norm_correction = 0.;
		RFLOAT thr_sum_dLL = 0., thr_sum_Pmax = 0.;

        // If the current images were smaller than the original size, fill the rest of wsum_model.sigma2_noise with the power_class spectrum of the images
        for (unsigned long img_id = 0; img_id < sp.nr_images; img_id++)
        {

            for (unsigned long ires = baseMLO->image_current_size[optics_group] / 2 + 1;
                 ires < baseMLO->image_full_size[optics_group] / 2 + 1; ires++)
            {
                // For multiple images, divide by sp.nr_images!
                DIRECT_A1D_ELEM(thr_wsum_sigma2_noise, ires) += DIRECT_A1D_ELEM(op.power_img[img_id], ires)/(RFLOAT)sp.nr_images;
                // Also extend the weighted sum of the norm_correction
                exp_wsum_norm_correction += DIRECT_A1D_ELEM(op.power_img[img_id], ires)/(RFLOAT)sp.nr_images;
            }
        }

        // Store norm_correction
        // Multiply by old value because the old norm_correction term was already applied to the image
        if (baseMLO->do_norm_correction && baseMLO->mymodel.nr_bodies == 1)
        {

            RFLOAT old_norm_correction = DIRECT_A2D_ELEM(baseMLO->exp_metadata, op.metadata_offset, METADATA_NORM);
            old_norm_correction /= baseMLO->mymodel.avg_norm_correction;
            // The factor two below is because exp_wsum_norm_correctiom is similar to sigma2_noise, which is the variance for the real/imag components
            // The variance of the total image (on which one normalizes) is twice this value!
            RFLOAT normcorr = old_norm_correction * sqrt(exp_wsum_norm_correction * 2.);
            thr_avg_norm_correction += normcorr;

            // Now set the new norm_correction in the relevant position of exp_metadata
            DIRECT_A2D_ELEM(baseMLO->exp_metadata, op.metadata_offset, METADATA_NORM) = normcorr;

            // Print warning for strange norm-correction values
            if (!((baseMLO->iter == 1 && baseMLO->do_firstiter_cc) || baseMLO->do_always_cc) && DIRECT_A2D_ELEM(baseMLO->exp_metadata, op.metadata_offset, METADATA_NORM) > 10.)
            {
                std::cout << " WARNING: norm_correction= "<< DIRECT_A2D_ELEM(baseMLO->exp_metadata, op.metadata_offset, METADATA_NORM)
                        << " for particle " << op.part_id
                        << "; Are your groups large enough? Or is the reference on the correct greyscale?" << std::endl;
            }

        }

        // Store weighted sums for scale_correction
        if (baseMLO->do_scale_correction)
        {

            // Divide XA by the old scale_correction and AA by the square of that, because was incorporated into Fctf
            exp_wsum_scale_correction_XA /= baseMLO->mymodel.scale_correction[group_id];
            exp_wsum_scale_correction_AA /= baseMLO->mymodel.scale_correction[group_id] * baseMLO->mymodel.scale_correction[group_id];

            thr_wsum_signal_product_spectra += exp_wsum_scale_correction_XA;
            thr_wsum_reference_power_spectra += exp_wsum_scale_correction_AA;
        }

        delete _sws; _sws = new acc_stage_timer::Scope(acc_stage_timer::SW_DLL);
        // Calculate DLL for each particle
        RFLOAT logsigma2 = 0.;
        RFLOAT remap_image_sizes = (baseMLO->mymodel.ori_size * baseMLO->mymodel.pixel_size) / (my_image_size * my_pixel_size);
        // BB2: logsigma2 is the same for every particle with the same optics group, nr_images, Mresol_fine and
        // sigma2_noise. Cache the value of the unchanged loop per thread, keyed by exact copies of those inputs
        // (memcmp), so the result is bitwise identical. RELION_BB2_DLL_CACHE=0 = original per-particle loop.
        static const bool bb2_on = !(std::getenv("RELION_BB2_DLL_CACHE") != nullptr && std::getenv("RELION_BB2_DLL_CACHE")[0] == '0');
        struct BB2Key { int og = -1; int nimg = -1; RFLOAT remap = 0.; std::vector<int> mres; std::vector<RFLOAT> sig; RFLOAT val = 0.; };
        thread_local BB2Key bb2;
        const MultidimArray<int> &bb2_mres = baseMLO->Mresol_fine[optics_group];
        const MultidimArray<RFLOAT> &bb2_sig = baseMLO->mymodel.sigma2_noise[optics_group];
        const bool bb2_hit = bb2_on && bb2.og == optics_group && bb2.nimg == (int)sp.nr_images &&
            std::memcmp(&bb2.remap, &remap_image_sizes, sizeof(RFLOAT)) == 0 &&
            bb2.mres.size() == (size_t)NZYXSIZE(bb2_mres) && bb2.sig.size() == (size_t)NZYXSIZE(bb2_sig) &&
            std::memcmp(bb2.mres.data(), MULTIDIM_ARRAY(bb2_mres), bb2.mres.size() * sizeof(int)) == 0 &&
            std::memcmp(bb2.sig.data(), MULTIDIM_ARRAY(bb2_sig), bb2.sig.size() * sizeof(RFLOAT)) == 0;
        if (bb2_hit)
            logsigma2 = bb2.val;
        else
        {
        FOR_ALL_DIRECT_ELEMENTS_IN_MULTIDIMARRAY(baseMLO->Mresol_fine[optics_group])
        {
            int ires = DIRECT_MULTIDIM_ELEM(baseMLO->Mresol_fine[optics_group], n);
            int ires_remapped = ROUND(remap_image_sizes * ires);
            // Note there is no sqrt in the normalisation term because of the 2-dimensionality of the complex-plane
            // Also exclude origin from logsigma2, as this will not be considered in the P-calculations
            if (ires > 0 && ires_remapped < XSIZE(baseMLO->mymodel.sigma2_noise[optics_group]))
                logsigma2 += sp.nr_images * log( 2. * PI * DIRECT_A1D_ELEM(baseMLO->mymodel.sigma2_noise[optics_group], ires_remapped));
        }
        if (bb2_on)
        {
            bb2.og = optics_group; bb2.nimg = (int)sp.nr_images; bb2.remap = remap_image_sizes; bb2.val = logsigma2;
            bb2.mres.assign(MULTIDIM_ARRAY(bb2_mres), MULTIDIM_ARRAY(bb2_mres) + NZYXSIZE(bb2_mres));
            bb2.sig.assign(MULTIDIM_ARRAY(bb2_sig), MULTIDIM_ARRAY(bb2_sig) + NZYXSIZE(bb2_sig));
        }
        }

        RFLOAT dLL;
        if ((baseMLO->iter==1 && baseMLO->do_firstiter_cc) || baseMLO->do_always_cc)
            dLL = -op.min_diff2/sp.nr_images;
        else
            dLL = log(op.sum_weight) - op.min_diff2 - logsigma2;

        // Store dLL of each image in the output array, and keep track of total sum
        DIRECT_A2D_ELEM(baseMLO->exp_metadata, op.metadata_offset, METADATA_DLL) = dLL;
        thr_sum_dLL += dLL;

        // Also store sum of Pmax
        thr_sum_Pmax += DIRECT_A2D_ELEM(baseMLO->exp_metadata, op.metadata_offset, METADATA_PMAX);


		delete _sws; _sws = new acc_stage_timer::Scope(acc_stage_timer::SW_CRIT);
		// Now, inside a global_mutex, update the other weighted sums among all threads
		#pragma omp critical(AccMLO_global)
        {
            long int igroup = baseMLO->mydata.getGroupId(op.part_id);
            int optics_group = baseMLO->mydata.getOpticsGroup(op.part_id);


            if (baseMLO->mydata.obsModel.getCtfPremultiplied(optics_group))
            {
                RFLOAT myscale = XMIPP_MAX(0.001, baseMLO->mymodel.scale_correction[igroup]);
                for (int img_id = 0; img_id < sp.nr_images; img_id++)
                {
                    FOR_ALL_DIRECT_ELEMENTS_IN_MULTIDIMARRAY(baseMLO->Mresol_fine[optics_group])
                    {
                        int ires = DIRECT_MULTIDIM_ELEM(baseMLO->Mresol_fine[optics_group], n);
                        if (ires > -1)
                            DIRECT_MULTIDIM_ELEM(thr_wsum_ctf2, ires) +=
                                    myscale * DIRECT_MULTIDIM_ELEM(op.local_Fctf[img_id], n);
                    }
                }
            }

            if (do_subtomo_correction) {
                FOR_ALL_DIRECT_ELEMENTS_IN_MULTIDIMARRAY(baseMLO->Mresol_fine[optics_group]) {
                    int ires = DIRECT_MULTIDIM_ELEM(baseMLO->Mresol_fine[optics_group], n);
                    if (ires > -1)
                        DIRECT_MULTIDIM_ELEM(thr_wsum_stMulti, ires) += DIRECT_MULTIDIM_ELEM(
                                exp_local_STMulti, n);
                }
            }

            int my_image_size = baseMLO->mydata.getOpticsImageSize(optics_group);
            RFLOAT my_pixel_size = baseMLO->mydata.getOpticsPixelSize(optics_group);
            RFLOAT remap_image_sizes =
                    (baseMLO->mymodel.ori_size * baseMLO->mymodel.pixel_size) / (my_image_size * my_pixel_size);
            FOR_ALL_DIRECT_ELEMENTS_IN_ARRAY1D(thr_wsum_sigma2_noise) {
                int i_resam = ROUND(i * remap_image_sizes);
                if (i_resam < XSIZE(baseMLO->wsum_model.sigma2_noise[optics_group])) {
                    DIRECT_A1D_ELEM(baseMLO->wsum_model.sigma2_noise[optics_group], i_resam) += DIRECT_A1D_ELEM(
                            thr_wsum_sigma2_noise, i);
                    DIRECT_A1D_ELEM(baseMLO->wsum_model.sumw_ctf2[optics_group], i_resam) += DIRECT_A1D_ELEM(
                            thr_wsum_ctf2, i);

                    if (do_subtomo_correction)
                        DIRECT_A1D_ELEM(baseMLO->wsum_model.sumw_stMulti[optics_group], i_resam) += DIRECT_A1D_ELEM(
                                thr_wsum_stMulti, i);
                }
            }
            baseMLO->wsum_model.sumw_group[optics_group] += thr_sumw_group;
            if (baseMLO->do_scale_correction) {
                baseMLO->wsum_model.wsum_signal_product[igroup] += thr_wsum_signal_product_spectra;
                baseMLO->wsum_model.wsum_reference_power[igroup] += thr_wsum_reference_power_spectra;
            }
            for (int n = 0; n < baseMLO->mymodel.nr_classes; n++) {
                baseMLO->wsum_model.pdf_class[n] += thr_wsum_pdf_class[n];
                if (baseMLO->mymodel.ref_dim == 2) {
                    XX(baseMLO->wsum_model.prior_offset_class[n]) += thr_wsum_prior_offsetx_class[n];
                    YY(baseMLO->wsum_model.prior_offset_class[n]) += thr_wsum_prior_offsety_class[n];
                }
            }

            for (int n = 0; n < baseMLO->mymodel.nr_classes * baseMLO->mymodel.nr_bodies; n++) {
                if (!(baseMLO->do_skip_align || baseMLO->do_skip_rotate))
                {
                    if (bb3_sparse)
                    {
                        for (long k : bb3_touched[n])
                            DIRECT_MULTIDIM_ELEM(baseMLO->wsum_model.pdf_direction[n], k) += bb3_val[n][k];
                    }
                    else
                        baseMLO->wsum_model.pdf_direction[n] += thr_wsum_pdf_direction[n];
                }
            }

            baseMLO->wsum_model.sigma2_offset += thr_wsum_sigma2_offset;

            if (baseMLO->do_norm_correction && baseMLO->mymodel.nr_bodies == 1)
                baseMLO->wsum_model.avg_norm_correction += thr_avg_norm_correction;


            baseMLO->wsum_model.LL += thr_sum_dLL;
            baseMLO->wsum_model.ave_Pmax += thr_sum_Pmax;

        } // end pragma lock
	} // end if !do_skip_maximization

	if (bb3_sparse)   // restore the zero-maintained scratch rows
		for (size_t r = 0; r < bb3_rows; r++)
		{
			for (long k : bb3_touched[r]) { bb3_val[r][k] = 0.; bb3_mark[r][k] = 0; }
			bb3_touched[r].clear();
		}

	delete _sws;
	CTOC(accMLO->timer,"store_post_gpu");
#ifdef TIMING
	if (op.part_id == baseMLO->exp_my_first_part_id)
		baseMLO->timer.toc(baseMLO->TIMING_ESP_WSUM);
#endif
}

// ----------------------------------------------------------------------------
// -------------------- accDoExpectationOneParticle ---------------------------
// ----------------------------------------------------------------------------
template <class MlClass>
void accDoExpectationOneParticle(MlClass *myInstance, unsigned long part_id_sorted, int thread_id, AccPtrFactory ptrFactory)
{
	acc_stage_timer::Scope _acc_stage_total(acc_stage_timer::ONE_PARTICLE);
	SamplingParameters sp;
	MlOptimiser *baseMLO = myInstance->baseMLO;

	CTIC(timer,"oneParticle");
#ifdef TIMING
	// Only time one thread
	if (thread_id == 0)
		baseMLO->timer.tic(baseMLO->TIMING_ESP_DIFF2_A);
#endif

	long int part_id = baseMLO->mydata.sorted_idx[part_id_sorted];
	sp.nr_images = baseMLO->mydata.numberOfImagesInParticle(part_id);

	OptimisationParamters op(sp.nr_images, part_id, baseMLO->mydata.is_tomo);
	if (baseMLO->mydata.is_3D)
		op.FstMulti.resize(sp.nr_images);

	// In the first iteration, multiple seeds will be generated
	// A single random class is selected for each pool of images, and one does not marginalise over the orientations
	// The optimal orientation is based on signal-product (rather than the signal-intensity sensitive Gaussian)
	// If do_firstiter_cc, then first perform a single iteration with K=1 and cross-correlation criteria, afterwards

	// Decide which classes to integrate over (for random class assignment in 1st iteration)
	sp.iclass_min = 0;
	sp.iclass_max = baseMLO->mymodel.nr_classes - 1;
	// low-pass filter again and generate the seeds
	if (baseMLO->do_generate_seeds)
	{
		if (baseMLO->do_firstiter_cc && baseMLO->iter == 1)
		{
			// In first (CC) iter, use a single reference (and CC)
			sp.iclass_min = sp.iclass_max = 0;
		}
		else if ( (baseMLO->do_firstiter_cc && baseMLO->iter == 2) ||

				(!baseMLO->do_firstiter_cc && baseMLO->iter == 1))
		{
			// In second CC iter, or first iter without CC: generate the seeds
			// Now select a single random class
			// exp_part_id is already in randomized order (controlled by -seed)
			// WARNING: USING SAME iclass_min AND iclass_max FOR SomeParticles!!
			// Make sure random division is always the same with the same seed
			long int idx = part_id_sorted - baseMLO->exp_my_first_part_id;
			if (idx >= baseMLO->exp_random_class_some_particles.size())
				REPORT_ERROR("BUG: expectationOneParticle idx>random_class_some_particles.size()");
			sp.iclass_min = sp.iclass_max = baseMLO->exp_random_class_some_particles[idx];
		}
	}
    // Loop over all bodies of the multi-body refinement
    // Basically, subsequently align and store weighted sums for each body
    for (int ibody = 0; ibody < baseMLO->mymodel.nr_bodies; ibody++)
    {

    	OptimisationParamters op(sp.nr_images, part_id, baseMLO->mydata.is_tomo);
		if (baseMLO->mydata.is_3D)
			op.FstMulti.resize(sp.nr_images);

		// Skip this body if keep_fixed_bodies[ibody] or if it's angular accuracy is worse than 1.5x the sampling rate
    	if ( baseMLO->mymodel.nr_bodies > 1 && baseMLO->mymodel.keep_fixed_bodies[ibody] > 0)
			continue;

		// Global exp_metadata array has metadata of all particles. Where does part_id start?
		for (long int iori = baseMLO->exp_my_first_part_id; iori <= baseMLO->exp_my_last_part_id; iori++)
		{
			if (iori == part_id_sorted) break;
			op.metadata_offset += 1;
		}
#ifdef TIMING
// Only time one thread
if (thread_id == 0)
baseMLO->timer.toc(baseMLO->TIMING_ESP_DIFF2_A);
#endif
		CTIC(timer,"getFourierTransformsAndCtfs");
		ACC_STAGE(FT_CTF, getFourierTransformsAndCtfsStaged<MlClass>(part_id, op, sp, baseMLO, myInstance, ptrFactory, ibody));
		CTOC(timer,"getFourierTransformsAndCtfs");

		// To deal with skipped alignments/rotations
		if (baseMLO->do_skip_align)
		{
			sp.itrans_min = sp.itrans_max = sp.idir_min = sp.idir_max = sp.ipsi_min = sp.ipsi_max =
					part_id_sorted - baseMLO->exp_my_first_part_id;
		}
		else
		{
			sp.itrans_min = 0;
			sp.itrans_max = baseMLO->sampling.NrTranslationalSamplings() - 1;
		}
		if (baseMLO->do_skip_align || baseMLO->do_skip_rotate)
		{
			sp.idir_min = sp.idir_max = sp.ipsi_min = sp.ipsi_max =
					part_id_sorted - baseMLO->exp_my_first_part_id;
		}
		else if (baseMLO->do_only_sample_tilt)
		{
			sp.idir_min = 0;
			sp.idir_max = baseMLO->sampling.NrDirections(0, &op.pointer_dir_nonzeroprior) - 1;
			sp.ipsi_min = sp.ipsi_max = part_id_sorted - baseMLO->exp_my_first_part_id;

		}
		else
		{
			sp.idir_min = sp.ipsi_min = 0;
			sp.idir_max = baseMLO->sampling.NrDirections(0, &op.pointer_dir_nonzeroprior) - 1;
			sp.ipsi_max = baseMLO->sampling.NrPsiSamplings(0, &op.pointer_psi_nonzeroprior ) - 1;
		}

		// Initialise significant weight to minus one, so that all coarse sampling points will be handled in the first pass
		op.significant_weight = -1.;

		// Only perform a second pass when using adaptive oversampling
		//int nr_sampling_passes = (baseMLO->adaptive_oversampling > 0) ? 2 : 1;
		// But on the gpu the data-structures are different between passes, so we need to make a symbolic pass to set the weights up for storeWS
		int nr_sampling_passes = 2;
        // This will not work for maxCC!
        if (baseMLO->adaptive_oversampling == 0 && (baseMLO->do_firstiter_cc || baseMLO->do_always_cc) )
            REPORT_ERROR("ERROR-SHWS23sep2022: GPU code will not work for maxCC without oversampling...");

		/// -- This is a iframe-indexed vector, each entry of which is a dense data-array. These are replacements to using
		//    Mweight in the sparse (Fine-sampled) pass, coarse is unused but created empty input for convert ( FIXME )
		IndexedDataArray CoarsePassWeights(ptrFactory);
		IndexedDataArray FinePassWeights(ptrFactory);

		// -- This is a iframe-indexed vector, each entry of which is a class-indexed vector of masks, one for each
		//    class in FinePassWeights
		std::vector <IndexedDataArrayMask > FinePassClassMasks( std::vector <IndexedDataArrayMask >(baseMLO->mymodel.nr_classes, ptrFactory));

		// -- This is a iframe-indexed vector, each entry of which is parameters used in the projection-operations *after* the
		//    coarse pass, declared here to keep scope to storeWS
		ProjectionParams FineProjectionData( baseMLO->mymodel.nr_classes);

        // See commented out print statements in convertAllSquaredDifferences....
        //if (baseMLO->adaptive_oversampling == 0 && baseMLO->do_firstiter_cc)
        //    REPORT_ERROR("ERROR; somehow oversampling==0 and firstiter_cc are giving non-reproducible results.... DEBUG later...  (randomly changing with subsequent runs)");


        for (int ipass = 0; ipass < nr_sampling_passes; ipass++)
		{
			CTIC(timer,"weightPass");
#ifdef TIMING
// Only time one thread
if (thread_id == 0)
baseMLO->timer.tic(baseMLO->TIMING_ESP_DIFF2_B);
#endif

			// Use coarse sampling in the first pass, oversampled one the second pass
			sp.current_oversampling = (ipass == 0) ? 0 : baseMLO->adaptive_oversampling;

			sp.nr_dir = (baseMLO->do_skip_align || baseMLO->do_skip_rotate) ? 1 : baseMLO->sampling.NrDirections(0, &op.pointer_dir_nonzeroprior);
			sp.nr_psi = (baseMLO->do_skip_align || baseMLO->do_skip_rotate) ? 1 : baseMLO->sampling.NrPsiSamplings(0, &op.pointer_psi_nonzeroprior);
			sp.nr_trans = (baseMLO->do_skip_align) ? 1 : baseMLO->sampling.NrTranslationalSamplings();
			sp.nr_oversampled_rot = baseMLO->sampling.oversamplingFactorOrientations(sp.current_oversampling);
			sp.nr_oversampled_trans = baseMLO->sampling.oversamplingFactorTranslations(sp.current_oversampling);
#ifdef TIMING
// Only time one thread
if (thread_id == 0)
baseMLO->timer.toc(baseMLO->TIMING_ESP_DIFF2_B);
#endif

			op.min_diff2 = 0.;

            if (ipass == 0)
			{
				unsigned long weightsPerPart(baseMLO->mymodel.nr_classes * sp.nr_dir * sp.nr_psi * sp.nr_trans * sp.nr_oversampled_rot * sp.nr_oversampled_trans);

				op.Mweight.resizeNoCp(1,1,1, weightsPerPart);

				AccPtr<XFLOAT> Mweight = ptrFactory.make<XFLOAT>();

				Mweight.setSize(weightsPerPart);
				Mweight.setHostPtr(op.Mweight.data);
#if defined(_SYCL_ENABLED) && defined(USE_ONEDPL)
				Mweight.setStreamAccType(myInstance->getSyclDevice());
#endif
				Mweight.deviceAlloc();
				deviceInitValue<XFLOAT>(Mweight, std::numeric_limits<XFLOAT>::lowest());
                // SHWS 7July2022: not entirely sure about how this works, but as I'm adding to the diff2 for loop over all img_id, this can no longer be a large negative value...
                //deviceInitValue<XFLOAT>(Mweight, 0.);

				CTIC(timer,"getAllSquaredDifferencesCoarse");
				ACC_STAGE(D2_COARSE, getAllSquaredDifferencesCoarse<MlClass>(ipass, op, sp, baseMLO, myInstance, Mweight, ptrFactory, ibody));
				CTOC(timer,"getAllSquaredDifferencesCoarse");

				CTIC(timer,"convertAllSquaredDifferencesToWeightsCoarse");
				ACC_STAGE(W_COARSE, convertAllSquaredDifferencesToWeights<MlClass>(ipass, op, sp, baseMLO, myInstance, CoarsePassWeights, FinePassClassMasks, Mweight, ptrFactory, ibody));
                CTOC(timer,"convertAllSquaredDifferencesToWeightsCoarse");
				if (i95Debug(baseMLO, op))
					fprintf(stderr, "I95_DEBUG part=%lu pass0 itrans=[%lu,%lu] idir=[%lu,%lu] nr_trans=%lu nr_dir=%lu nr_psi=%lu min_diff2=%.6g sum_w=%.6g sig_w=%.6g nsig=%ld\n",
					        op.part_id, sp.itrans_min, sp.itrans_max, sp.idir_min, sp.idir_max, (unsigned long)sp.nr_trans, (unsigned long)sp.nr_dir,
					        (unsigned long)sp.nr_psi, (double)op.min_diff2, (double)op.sum_weight, (double)op.significant_weight,
					        (long)std::count(op.Mcoarse_significant.data, op.Mcoarse_significant.data + op.Mcoarse_significant.nzyxdim, true));
			}
			else
			{
#ifdef TIMING
// Only time one thread
if (thread_id == 0)
baseMLO->timer.tic(baseMLO->TIMING_ESP_DIFF2_D);
#endif
                // -- go through all classes and generate projectionsetups for all classes - to be used in getASDF and storeWS below --
                // the reason to do this globally is subtle - we want the orientation_num of all classes to estimate a largest possible
                // weight-array, which would be insanely much larger than necessary if we had to assume the worst.
                acc_stage_timer::Scope *_fs = new acc_stage_timer::Scope(acc_stage_timer::FINE_SETUP);
                FineProjectionData.orientationNumAllClasses = 0;
                for (int exp_iclass = sp.iclass_min; exp_iclass <= sp.iclass_max; exp_iclass++)
                {
                    if (exp_iclass > 0)
                        FineProjectionData.class_idx[exp_iclass] = FineProjectionData.rots.size();
                    FineProjectionData.class_entries[exp_iclass] = 0;

                    CTIC(timer, "generateProjectionSetup");
                    FineProjectionData.orientationNumAllClasses += generateProjectionSetupFine(
                            op,
                            sp,
                            baseMLO,
                            exp_iclass,
                            FineProjectionData);
                    CTOC(timer, "generateProjectionSetup");

                }

                //set a maximum possible size for all weights (to be reduced by significance-checks)
                // SHWS 6Jul2022: assume dataSize of FineProjectionData is the same for all img_id
                size_t dataSize = FineProjectionData.orientationNumAllClasses*sp.nr_trans*sp.nr_oversampled_trans;
#ifdef _SYCL_ENABLED
				FinePassWeights.setStreamAccType_all(myInstance->getSyclDevice(), accSYCL);
				FinePassWeights.ihidden_overs.setAccType(accCPU);
				assert(dataSize > 0);
#endif
                FinePassWeights.setDataSize(dataSize);
                FinePassWeights.dual_alloc_all();
                delete _fs;

#ifdef TIMING
// Only time one thread
if (thread_id == 0)
baseMLO->timer.toc(baseMLO->TIMING_ESP_DIFF2_D);
#endif

                //AccPtrBundle bundleD2(ptrFactory.makeBundle());
				//bundleD2.setSize(2*(FineProjectionData.orientationNumAllClasses*sp.nr_trans*sp.nr_oversampled_trans)*sizeof(unsigned long));
				//bundleD2.allAlloc();

                CTIC(timer,"getAllSquaredDifferencesFine");
				ACC_STAGE(D2_FINE, getAllSquaredDifferencesFine<MlClass>(ipass, op, sp, baseMLO, myInstance, FinePassWeights, FinePassClassMasks, FineProjectionData, ptrFactory, ibody));
#ifdef _CUDA_ENABLED
				if (getenv("RELION_I95_DEBUG") != NULL)
				{
					double md2 = 0; float w0 = 0; size_t nw = FinePassWeights.weights.getSize();
					DEBUG_HANDLE_ERROR(cudaStreamSynchronize(cudaStreamPerThread));
					DEBUG_HANDLE_ERROR(cudaDeviceSynchronize());
					DEBUG_HANDLE_ERROR(cudaMemcpy(&md2, &(myInstance->devScalars->min_diff2), sizeof(double), cudaMemcpyDeviceToHost));
					if (nw > 0) DEBUG_HANDLE_ERROR(cudaMemcpy(&w0, ~FinePassWeights.weights, sizeof(float), cudaMemcpyDeviceToHost));
					static std::atomic<int> nprint(0);
					if (nprint++ < 40)
						fprintf(stderr, "I95_FINE part=%lu iclass=[%lu,%lu] nw=%zu fine_diff2_0=%.8g dev_min_diff2=%.8g\n", op.part_id, sp.iclass_min, sp.iclass_max, nw, (double)w0, md2);
				}
#endif
				CTOC(timer,"getAllSquaredDifferencesFine");

				AccPtr<XFLOAT> Mweight = ptrFactory.make<XFLOAT>(); //DUMMY

				CTIC(timer,"convertAllSquaredDifferencesToWeightsFine");
                ACC_STAGE(W_FINE, convertAllSquaredDifferencesToWeights<MlClass>(ipass, op, sp, baseMLO, myInstance, FinePassWeights, FinePassClassMasks, Mweight, ptrFactory, ibody));
                CTOC(timer,"convertAllSquaredDifferencesToWeightsFine");
				if (i95Debug(baseMLO, op))
					fprintf(stderr, "I95_DEBUG part=%lu pass1 orient_all=%lu weights=%zu min_diff2=%.6g sum_w=%.6g sig_w=%.6g max_w=%.6g max_fine=%zu\n",
					        op.part_id, (unsigned long)FineProjectionData.orientationNumAllClasses, (size_t)FinePassWeights.weights.getSize(),
					        (double)op.min_diff2, (double)op.sum_weight, (double)op.significant_weight, (double)op.max_weight, (size_t)op.max_index.fineIdx);

			}

			CTOC(timer,"weightPass");
		}
#ifdef TIMING
// Only time one thread
if (thread_id == 0)
baseMLO->timer.tic(baseMLO->TIMING_ESP_DIFF2_E);
#endif

		// For the reconstruction step use mymodel.current_size!
		// as of 3.1, no longer necessary?
		sp.current_image_size = baseMLO->mymodel.current_size;
        AccPtrBundle bundleSWS(ptrFactory.makeBundle());

        bundleSWS.setSize(2*(FineProjectionData.orientationNumAllClasses)*sizeof(unsigned long));
        bundleSWS.allAlloc();

#if defined(_SYCL_ENABLED) && defined(USE_ONEDPL)
		FinePassWeights.setAccType_all(accCPU);
		for (unsigned long exp_iclass = sp.iclass_min; exp_iclass <= sp.iclass_max; exp_iclass++)
		{
			FinePassClassMasks[exp_iclass].jobOrigin.setAccType(accCPU);
			FinePassClassMasks[exp_iclass].jobExtent.setAccType(accCPU);
		}
#endif

#ifdef TIMING
// Only time one thread
if (thread_id == 0)
baseMLO->timer.toc(baseMLO->TIMING_ESP_DIFF2_E);
#endif
		CTIC(timer,"storeWeightedSums");
		ACC_STAGE(STORE_WSUMS, storeWeightedSums<MlClass>(op, sp, baseMLO, myInstance, FinePassWeights, FineProjectionData, FinePassClassMasks, ptrFactory, ibody, bundleSWS));
		CTOC(timer,"storeWeightedSums");

        FinePassWeights.dual_free_all();
    }

	CTOC(timer,"oneParticle");
}
