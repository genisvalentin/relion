/*
#undef ALTCPU
#ifdef _CUDA_ENABLED
#include <cuda_runtime.h>
#include "src/acc/cuda/cuda_settings.h"
#include "src/acc/cuda/cuda_kernels/BP.cuh"
#elif _HIP_ENABLED
#include <hip/hip_runtime.h>
#include "src/acc/hip/hip_settings.h"
#include "src/acc/hip/hip_kernels/BP.h"
#endif
#include "src/macros.h"
#include "src/error.h"
*/
#ifdef _CUDA_ENABLED
#include <cstdint>
#include "src/acc/cuda/architecture_policy.h"
#include "src/acc/cuda/cuda_kernels/diff2_coarse_tiled.cuh"
#include "src/acc/cuda/i93_act.cuh"
	using deviceStream_t = cudaStream_t;
#elif _HIP_ENABLED
	using deviceStream_t = hipStream_t;
#elif _SYCL_ENABLED
	#include "src/acc/sycl/sycl_virtual_dev.h"
	using deviceStream_t = virtualSYCL*;
#else
	using deviceStream_t = float;
#endif

long int makeJobsForDiff2Fine(
		OptimisationParamters &op,  SamplingParameters &sp,
		long int orientation_num, long int translation_num,
		ProjectionParams &FineProjectionData,
		std::vector< long unsigned > &iover_transes,
		std::vector< long unsigned > &ihiddens,
		long int nr_over_orient, long int nr_over_trans,
		IndexedDataArray &FPW, // FPW=FinePassWeights
		IndexedDataArrayMask &dataMask,
		int chunk,
		bool grouped)
{
	long unsigned w_base = dataMask.firstPos, w(0), k(0);
	// be on the safe side with the jobArrays: make them as large as they could possibly be
	// (this will be reduced at exit of this function)
	// I61: plus one entry. After an orientation with significant translations the loop below opens the next job
	// (jobOrigin[k], jobExtent[k] with k = number of jobs so far). With one fine translation (e.g. --oversampling 0
	// and a single offset) and every orientation significant, that is entry orientation_num*translation_num, one
	// past the stock allocation: a heap overflow that glibc reported later as an abort in an unrelated malloc.
	dataMask.setNumberOfJobs(orientation_num*translation_num + 1);
	dataMask.setNumberOfWeights(orientation_num*translation_num);
	dataMask.jobOrigin.freeHostIfSet();
	dataMask.jobExtent.freeHostIfSet();
	dataMask.jobOrigin.hostAlloc();
	dataMask.jobExtent.hostAlloc();

	dataMask.jobOrigin[k]=0;
	for (long unsigned i = 0; i < orientation_num; i++)
	{
		dataMask.jobExtent[k]=0;
		long int tk=0;
		long int iover_rot = FineProjectionData.iover_rots[i];
		for (long unsigned j = 0; j < translation_num; j++)
		{
			long int iover_trans = iover_transes[j];
			long int ihidden = FineProjectionData.iorientclasses[i] * sp.nr_trans + ihiddens[j];

			if(DIRECT_A1D_ELEM(op.Mcoarse_significant, ihidden)==1)
			{
				FPW.rot_id[w_base+w] = FineProjectionData.iorientclasses[i] % (sp.nr_dir*sp.nr_psi); 	// where to look for priors etc
				FPW.rot_idx[w_base+w] = i;					// which rot for this significant task
				FPW.trans_idx[w_base+w] = j;					// which trans       - || -
				FPW.ihidden_overs[w_base+w]= (ihidden * nr_over_orient + iover_rot) * nr_over_trans + iover_trans;

				if(tk>=chunk)
				{
					tk=0;             // reset counter
					k++;              // use new element
					dataMask.jobOrigin[k]=w;
					dataMask.jobExtent[k]=0;   // prepare next element for ++ incrementing
				}
				tk++;                 		   // increment limit-checker
				dataMask.jobExtent[k]++;       // increment number of transes this job
				w++;
			}
			else if(tk!=0 && !grouped) // start a new one with the same rotidx - we expect transes to be sequential.
			{                          // (H13-FD3 grouped jobs carry per-entry translation indices: no split)
				tk=0;             // reset counter
				k++;              // use new element
				dataMask.jobOrigin[k]=w;
				dataMask.jobExtent[k]=0;   // prepare next element for ++ incrementing
			}
		}
		if(tk>0) // use new element (if tk==0) then we are currently on an element with no signif, so we should continue using this element
		{
			k++;
			dataMask.jobOrigin[k]=w;
			dataMask.jobExtent[k]=0;
		}
	}
	if(dataMask.jobExtent[k]!=0) // if we started putting somehting in last element, then the count is one higher than the index
		k+=1;

	dataMask.setNumberOfJobs(k);
	dataMask.setNumberOfWeights(w);
//	if(dataMask.weightNum>0)
//	{
//		dataMask.jobOrigin.device_alloc();
//		dataMask.jobExtent.device_alloc();
//	}
	return(w);
}

#ifdef _CUDA_ENABLED
// For short rows, decode the coarse mask once for all consecutive oversampled
// orientations of the same parent. Consume set bits in increasing order.
size_t makeJobsForDiff2FineRuns(const OptimisationParamters &op, const SamplingParameters &sp,
        size_t rows, size_t translation_num, const ProjectionParams &projection,
        size_t nr_over_orient, size_t nr_over_trans, IndexedDataArray &fpw,
        IndexedDataArrayMask &mask, size_t chunk, bool grouped)
{
    mask.setNumberOfJobs(rows * translation_num);
    mask.jobOrigin.freeHostIfSet();
    mask.jobExtent.freeHostIfSet();
    mask.jobOrigin.hostAlloc();
    mask.jobExtent.hostAlloc();
    auto *origin = mask.jobOrigin.getHostPtr(), *extent = mask.jobExtent.getHostPtr();
    auto *rid = fpw.rot_id.getHostPtr() + mask.firstPos;
    auto *rot = fpw.rot_idx.getHostPtr() + mask.firstPos;
    auto *trans = fpw.trans_idx.getHostPtr() + mask.firstPos;
    auto *hidden = fpw.ihidden_overs.getHostPtr() + mask.firstPos;
    const size_t children = sp.nr_oversampled_trans;
    const size_t orientations_per_class = size_t(sp.nr_dir) * sp.nr_psi;
    size_t jobs = 0, weights = 0, parent = 0, rid_value = 0;
    uint64_t significant = 0;
    for (size_t i = 0; i < rows; ++i)
    {
        const size_t current = projection.iorientclasses[i];
        if (i == 0 || current != parent)
        {
            parent = current;
            rid_value = parent % orientations_per_class;
            significant = 0;
            const bool *row = op.Mcoarse_significant.data + parent * sp.nr_trans;
            for (size_t t = 0; t < size_t(sp.nr_trans); ++t)
                significant |= uint64_t(row[t]) << t;
        }

        const size_t over_rot = projection.iover_rots[i];
        size_t room = 0, previous = 0;
        for (uint64_t bits = significant; bits; bits &= bits - 1)
        {
            const size_t t = __builtin_ctzll(bits);
            if (!grouped && t != previous + 1)
                room = 0;
            previous = t;
            const size_t trans_base = t * children;
            const size_t hidden_base = ((parent * sp.nr_trans + t) * nr_over_orient + over_rot) * nr_over_trans;
            for (size_t child = 0; child < children;)
            {
                if (room == 0)
                {
                    origin[jobs] = weights;
                    extent[jobs++] = 0;
                    room = chunk;
                }
                const size_t take = std::min(room, children - child);
                room -= take;
                extent[jobs - 1] += take;
                const size_t end = child + take;
                for (; child < end; ++child, ++weights)
                {
                    rid[weights] = rid_value;
                    rot[weights] = i;
                    trans[weights] = trans_base + child;
                    hidden[weights] = hidden_base + child;
                }
            }
        }
    }
    mask.setNumberOfJobs(jobs);
    mask.setNumberOfWeights(weights);
    return weights;
}
#endif

long int  makeJobsForCollect(IndexedDataArray &FPW,
    IndexedDataArrayMask &dataMask, unsigned long NewJobNum) // FPW=FinePassWeights
{
	// reset the old (diff2Fine) job-definitions
//	dataMask.jobOrigin.free_host();
//    dataMask.jobOrigin.free_device();
//    dataMask.jobExtent.free_host();
//    dataMask.jobExtent.free_device();
    dataMask.setNumberOfJobs(NewJobNum);
//    dataMask.jobOrigin.hostAlloc();
//    dataMask.jobExtent.hostAlloc();

	long int jobid=0;
	dataMask.jobOrigin[jobid]=0;
	dataMask.jobExtent[jobid]=1;
    long int crot =FPW.rot_idx[jobid]; // set current rot
	for(long int n=1; n<FPW.rot_idx.getSize(); n++)
	{
        if(FPW.rot_idx[n]==crot)
		{
            dataMask.jobExtent[jobid]++;
		}
		else
		{
			jobid++;
            dataMask.jobExtent[jobid]=1;
			dataMask.jobOrigin[jobid]=n;
			crot=FPW.rot_idx[n];
		}
	}
	dataMask.setNumberOfJobs(jobid+1); // because max index is one less than size
//	dataMask.jobOrigin.putOnDevice();
//	dataMask.jobExtent.putOnDevice();

	return (jobid+1);
}

/*
 * Maps weights to a decoupled indexing of translations and orientations
 */
void mapWeights(
		unsigned long orientation_start,
		XFLOAT *mapped_weights,
		unsigned long orientation_num,
		unsigned long idxArr_start,
		unsigned long idxArr_end,
		unsigned long translation_num,
		XFLOAT *weights,
		long unsigned *rot_idx,
		long unsigned *trans_idx,
		unsigned long current_oversampling)
{

	for (long unsigned i = 0; i < orientation_num*translation_num; i++)
		mapped_weights[i] = std::numeric_limits<XFLOAT>::lowest();

	for (long unsigned i = idxArr_start; i < idxArr_end; i++)
		mapped_weights[ (rot_idx[i]-orientation_start) * translation_num + trans_idx[i] ]= weights[i];
}

void buildCorrImage(MlOptimiser *baseMLO,
		OptimisationParamters &op,
		AccPtr<XFLOAT> &corr_img,
		int img_id,
		long int group_id)
{

	// CC or not
	if((baseMLO->iter == 1 && baseMLO->do_firstiter_cc) || baseMLO->do_always_cc)
		for(size_t i = 0; i < corr_img.getSize(); i++)
			corr_img[i] = 1. / (op.local_sqrtXi2[img_id]*op.local_sqrtXi2[img_id]);
	else
		for(size_t i = 0; i < corr_img.getSize(); i++)
			corr_img[i] = *(op.local_Minvsigma2.data + i );

	// ctf-correction or not ( NOTE this is not were the difference metric is ctf-corrected, but
	// rather where we apply the additional correction to make the GPU-specific arithmetic equal
	// to the CPU method)
	if (baseMLO->do_ctf_correction)
	{
		if (baseMLO->refs_are_ctf_corrected)
			for(size_t i = 0; i < corr_img.getSize(); i++)
				corr_img[i] *= DIRECT_MULTIDIM_ELEM(op.local_Fctf[img_id], i)*DIRECT_MULTIDIM_ELEM(op.local_Fctf[img_id], i);
	}

	// scale-correction or not ( NOTE this is not were the difference metric is scale-corrected, but
	// rather where we apply the additional correction to make the GPU-specific arithmetic equal
	// to the CPU method)
	XFLOAT myscale = baseMLO->mymodel.scale_correction[group_id];
	if (baseMLO->do_scale_correction)
		for(size_t i = 0; i < corr_img.getSize(); i++)
			corr_img[i] *= myscale * myscale;
}

void generateEulerMatrices(
		ProjectionParams &ProjectionData,
		XFLOAT *eulers,
		bool inverse,
		Matrix2D<RFLOAT> &L,
		Matrix2D<RFLOAT> &R)
{
	RFLOAT alpha, beta, gamma;
    RFLOAT ca, sa, cb, sb, cg, sg;
    RFLOAT cc, cs, sc, ss;

    Matrix2D<RFLOAT> A(3,3);

    bool doL = (L.mdimx == 3 && L.mdimy == 3);
    bool doR = (R.mdimx == 3 && R.mdimy == 3);

	for (long int i = 0; i < ProjectionData.rots.size(); i++)
	{
	    //TODO In a sense we're doing RAD2DEG just to do DEG2RAD here.
	    //The only place the degree value is actually used is in the metadata assignment.

	    alpha = DEG2RAD(ProjectionData.rots[i]);
	    beta  = DEG2RAD(ProjectionData.tilts[i]);
	    gamma = DEG2RAD(ProjectionData.psis[i]);

#ifdef RELION_SINGLE_PRECISION
	    sincosf(alpha, &sa, &ca);
	    sincosf(beta,  &sb, &cb);
	    sincosf(gamma, &sg, &cg);
#else
	    sincos(alpha, &sa, &ca);
	    sincos(beta,  &sb, &cb);
	    sincos(gamma, &sg, &cg);
#endif

	    cc = cb * ca;
	    cs = cb * sa;
	    sc = sb * ca;
	    ss = sb * sa;

	    A(0, 0) =  cg * cc - sg * sa;
	    A(0, 1) =  cg * cs + sg * ca;
	    A(0, 2) = -cg * sb;
	    A(1, 0) = -sg * cc - cg * sa;
	    A(1, 1) = -sg * cs + cg * ca;
	    A(1, 2) = sg * sb;
	    A(2, 0) = sc;
	    A(2, 1) = ss;
	    A(2, 2) = cb;

		if (doL)
			A = L * A;

		if (doR)
			A = A * R;

		if(inverse)
			A = A.inv();

		for (int m = 0; m < 3; m ++)
			for (int n = 0; n < 3; n ++)
				eulers[9 * i + (m*3 + n)] = A(m, n);
	}

}


long unsigned generateProjectionSetupFine(
		OptimisationParamters &op,
		SamplingParameters &sp,
		MlOptimiser *baseMLO,
		unsigned iclass,
		ProjectionParams &ProjectionData)
// FIXME : For coarse iteration this is **SLOW**    HERE ARE SOME NOTES FOR PARALLELIZING IT (GPU OFFLOAD):
/*
 *    Since it is based on push_back, parallelizing sould be fine given som atomic opreation appends,
 *    what takes time is looping through all this. The job-splitting in collect2jobs-preproccesing and
 *    divideOrientationsIntoBlockjobs() relies on chunks of shared orientations being adjacent in
 *    ProjectionData.rot_id (and thus also .rot_idx), but does not care which order those chunks appear
 *    in. So as long as a parallelilsm and "atomic push_back" is organised to use an orientation as a
 *    minimum unit, the job-splitting should be fine with the output.
 */
{
	//Local variables
	std::vector< RFLOAT > oversampled_rot, oversampled_tilt, oversampled_psi;
	long int orientation_num = 0;

	for (long int idir = sp.idir_min, iorient = 0; idir <= sp.idir_max; idir++)
	{
		for (long int ipsi = sp.ipsi_min; ipsi <= sp.ipsi_max; ipsi++, iorient++)
		{
			long int iorientclass = iclass * sp.nr_dir * sp.nr_psi + iorient;

			if (baseMLO->isSignificantAnyImageAnyTranslation(iorientclass, sp.itrans_min, sp.itrans_max, op.Mcoarse_significant))
			{
				// Now get the oversampled (rot, tilt, psi) triplets
				// This will be only the original (rot,tilt,psi) triplet in the first pass (sp.current_oversampling==0)
				baseMLO->sampling.getOrientations(idir, ipsi, sp.current_oversampling, oversampled_rot, oversampled_tilt, oversampled_psi,
						op.pointer_dir_nonzeroprior, op.directions_prior, op.pointer_psi_nonzeroprior, op.psi_prior);

				// Loop over all oversampled orientations (only a single one in the first pass)
				for (long int iover_rot = 0; iover_rot < sp.nr_oversampled_rot; iover_rot++)
				{
					ProjectionData.pushBackAll(	(long unsigned)iclass,
												oversampled_rot[iover_rot],
											    oversampled_tilt[iover_rot],
											    oversampled_psi[iover_rot],
											    iorientclass,
											    iover_rot 					);
					orientation_num ++;
				}
			}
		}
	}
	ProjectionData.orientation_num[iclass]=orientation_num;
	return orientation_num;
}

void runWavgKernel(
		AccProjectorKernel &projector,
		XFLOAT *eulers,
		XFLOAT *Fimg_real,
		XFLOAT *Fimg_imag,
		XFLOAT *trans_x,
		XFLOAT *trans_y,
		XFLOAT *trans_z,
		XFLOAT *sorted_weights,
		XFLOAT *ctfs,
		XFLOAT *wdiff2s_parts,
		XFLOAT *wdiff2s_AA,
		XFLOAT *wdiff2s_XA,
		OptimisationParamters &op,
		long unsigned orientation_num,
		long unsigned translation_num,
		unsigned long image_size,
		int img_id,
		int group_id,
		int exp_iclass,
		XFLOAT part_scale,
		bool refs_are_ctf_corrected,
		bool ctf_premultiplied,
		bool data_is_3D,
		deviceStream_t stream,
		const unsigned *act_list,
		unsigned act_n)
{
	//cudaFuncSetCacheConfig(cuda_kernel_wavg_fast, cudaFuncCachePreferShared);

	if (refs_are_ctf_corrected)
	{
		if(data_is_3D)
			AccUtilities::kernel_wavg<true,true,true,WAVG_BLOCK_SIZE_DATA3D>(
				eulers,
				projector,
				image_size,
				orientation_num,
				Fimg_real,
				Fimg_imag,
				trans_x,
				trans_y,
				trans_z,
				sorted_weights,
				ctfs,
				wdiff2s_parts,
				wdiff2s_AA,
				wdiff2s_XA,
				translation_num,
				(XFLOAT) op.sum_weight,
				(XFLOAT) op.significant_weight,
				part_scale,
				stream,
				act_list,
				act_n
				);
		else if (projector.mdlZ!=0)
#if defined ALTCPU || defined _SYCL_ENABLED
			AccUtilities::kernel_wavg<true,true,false,WAVG_BLOCK_SIZE_REF3D>(
#else
			AccUtilities::kernel_wavg<true,true,false,WAVG_BLOCK_SIZE>(
#endif
				eulers,
				projector,
				image_size,
				orientation_num,
				Fimg_real,
				Fimg_imag,
				trans_x,
				trans_y,
				trans_z,
				sorted_weights,
				ctfs,
				wdiff2s_parts,
				wdiff2s_AA,
				wdiff2s_XA,
				translation_num,
				(XFLOAT) op.sum_weight,
				(XFLOAT) op.significant_weight,
				part_scale,
				stream,
				act_list,
				act_n
				);
		else
#if defined ALTCPU || defined _SYCL_ENABLED
			AccUtilities::kernel_wavg<true,false,false,WAVG_BLOCK_SIZE_2D>(
#else
			AccUtilities::kernel_wavg<true,false,false,WAVG_BLOCK_SIZE>(
#endif
				eulers,
				projector,
				image_size,
				orientation_num,
				Fimg_real,
				Fimg_imag,
				trans_x,
				trans_y,
				trans_z,
				sorted_weights,
				ctfs,
				wdiff2s_parts,
				wdiff2s_AA,
				wdiff2s_XA,
				translation_num,
				(XFLOAT) op.sum_weight,
				(XFLOAT) op.significant_weight,
				part_scale,
				stream,
				act_list,
				act_n
				);
	}
	else
	{
		if(data_is_3D)
			AccUtilities::kernel_wavg<false,true,true,WAVG_BLOCK_SIZE_DATA3D>(
				eulers,
				projector,
				image_size,
				orientation_num,
				Fimg_real,
				Fimg_imag,
				trans_x,
				trans_y,
				trans_z,
				sorted_weights,
				ctfs,
				wdiff2s_parts,
				wdiff2s_AA,
				wdiff2s_XA,
				translation_num,
				(XFLOAT) op.sum_weight,
				(XFLOAT) op.significant_weight,
				part_scale,
				stream,
				act_list,
				act_n
				);
		else if (projector.mdlZ!=0)
#if defined ALTCPU || defined _SYCL_ENABLED
			AccUtilities::kernel_wavg<false,true,false,WAVG_BLOCK_SIZE_REF3D>(
#else
			AccUtilities::kernel_wavg<false,true,false,WAVG_BLOCK_SIZE>(
#endif
				eulers,
				projector,
				image_size,
				orientation_num,
				Fimg_real,
				Fimg_imag,
				trans_x,
				trans_y,
				trans_z,
				sorted_weights,
				ctfs,
				wdiff2s_parts,
				wdiff2s_AA,
				wdiff2s_XA,
				translation_num,
				(XFLOAT) op.sum_weight,
				(XFLOAT) op.significant_weight,
				part_scale,
				stream,
				act_list,
				act_n
				);
		else
#if defined ALTCPU || defined _SYCL_ENABLED
			AccUtilities::kernel_wavg<false,false,false,WAVG_BLOCK_SIZE_2D>(
#else
			AccUtilities::kernel_wavg<false,false,false,WAVG_BLOCK_SIZE>(
#endif
				eulers,
				projector,
				image_size,
				orientation_num,
				Fimg_real,
				Fimg_imag,
				trans_x,
				trans_y,
				trans_z,
				sorted_weights,
				ctfs,
				wdiff2s_parts,
				wdiff2s_AA,
				wdiff2s_XA,
				translation_num,
				(XFLOAT) op.sum_weight,
				(XFLOAT) op.significant_weight,
				part_scale,
				stream,
				act_list,
				act_n
				);
	}
#ifdef _CUDA_ENABLED
	LAUNCH_HANDLE_ERROR(cudaGetLastError());
#elif _HIP_ENABLED
	LAUNCH_HANDLE_ERROR(hipGetLastError());
#endif
}

void runBackProjectKernel(
		AccBackprojector &BP,
		AccProjectorKernel &projector,
		XFLOAT *d_img_real,
		XFLOAT *d_img_imag,
		XFLOAT *trans_x,
		XFLOAT *trans_y,
		XFLOAT *trans_z,
		XFLOAT* d_weights,
		XFLOAT* d_Minvsigma2s,
		XFLOAT* d_ctfs,
		unsigned long translation_num,
		XFLOAT significant_weight,
		XFLOAT weight_norm,
		XFLOAT *d_eulers,
		int imgX,
		int imgY,
		int imgZ,
		unsigned long imageCount,
		bool data_is_3D,
		bool do_grad,
		bool ctf_premultiplied,
		deviceStream_t optStream,
		[[maybe_unused]] int cudaComputeMajor)
{

	if(BP.mdlZ==1)
	{
#ifdef _CUDA_ENABLED
		if(do_grad)
			if(ctf_premultiplied)
				cuda_kernel_backproject2D_SGD<true><<<imageCount, BP_2D_BLOCK_SIZE, 0, optStream>>>(
						projector,
                                                d_img_real, d_img_imag,
						trans_x, trans_y,
						d_weights, d_Minvsigma2s, d_ctfs,
						translation_num, significant_weight, weight_norm, d_eulers,
						BP.d_mdlReal, BP.d_mdlImag, BP.d_mdlWeight,
						BP.maxR, BP.maxR2, BP.padding_factor,
						imgX, imgY, imgX*imgY,
						BP.mdlX, BP.mdlInitY);
			else
				cuda_kernel_backproject2D_SGD<false><<<imageCount, BP_2D_BLOCK_SIZE, 0, optStream>>>(
						projector,
                                                d_img_real, d_img_imag,
						trans_x, trans_y,
						d_weights, d_Minvsigma2s, d_ctfs,
						translation_num, significant_weight, weight_norm, d_eulers,
						BP.d_mdlReal, BP.d_mdlImag, BP.d_mdlWeight,
						BP.maxR, BP.maxR2, BP.padding_factor,
						imgX, imgY, imgX*imgY,
						BP.mdlX, BP.mdlInitY);
		else
			if(ctf_premultiplied)
				cuda_kernel_backproject2D<true><<<imageCount,BP_2D_BLOCK_SIZE,0,optStream>>>(
					d_img_real, d_img_imag,
					trans_x, trans_y,
					d_weights, d_Minvsigma2s, d_ctfs,
					translation_num, significant_weight, weight_norm, d_eulers,
					BP.d_mdlReal, BP.d_mdlImag, BP.d_mdlWeight,
					BP.maxR, BP.maxR2, BP.padding_factor,
					imgX, imgY, imgX*imgY,
					BP.mdlX, BP.mdlInitY);
			else
				cuda_kernel_backproject2D<false><<<imageCount,BP_2D_BLOCK_SIZE,0,optStream>>>(
					d_img_real, d_img_imag,
					trans_x, trans_y,
					d_weights, d_Minvsigma2s, d_ctfs,
					translation_num, significant_weight, weight_norm, d_eulers,
					BP.d_mdlReal, BP.d_mdlImag, BP.d_mdlWeight,
					BP.maxR, BP.maxR2, BP.padding_factor,
					imgX, imgY, imgX*imgY,
					BP.mdlX, BP.mdlInitY);
		LAUNCH_HANDLE_ERROR(cudaGetLastError());
#elif  _HIP_ENABLED
		if(do_grad)
			if(ctf_premultiplied)
				hipLaunchKernelGGL(HIP_KERNEL_NAME(hip_kernel_backproject2D_SGD<true>), dim3(imageCount), dim3(BP_2D_BLOCK_SIZE), 0, optStream,
						projector,
                        d_img_real, d_img_imag,
						trans_x, trans_y,
						d_weights, d_Minvsigma2s, d_ctfs,
						translation_num, significant_weight, weight_norm, d_eulers,
						BP.d_mdlReal, BP.d_mdlImag, BP.d_mdlWeight,
						BP.maxR, BP.maxR2, BP.padding_factor,
						imgX, imgY, imgX*imgY,
						BP.mdlX, BP.mdlInitY);
			else
				hipLaunchKernelGGL(HIP_KERNEL_NAME(hip_kernel_backproject2D_SGD<false>), dim3(imageCount), dim3(BP_2D_BLOCK_SIZE), 0, optStream,
						projector,
                        d_img_real, d_img_imag,
						trans_x, trans_y,
						d_weights, d_Minvsigma2s, d_ctfs,
						translation_num, significant_weight, weight_norm, d_eulers,
						BP.d_mdlReal, BP.d_mdlImag, BP.d_mdlWeight,
						BP.maxR, BP.maxR2, BP.padding_factor,
						imgX, imgY, imgX*imgY,
						BP.mdlX, BP.mdlInitY);
		else
			if(ctf_premultiplied)
				hipLaunchKernelGGL(HIP_KERNEL_NAME(hip_kernel_backproject2D<true>), dim3(imageCount), dim3(BP_2D_BLOCK_SIZE), 0, optStream,
					d_img_real, d_img_imag,
					trans_x, trans_y,
					d_weights, d_Minvsigma2s, d_ctfs,
					translation_num, significant_weight, weight_norm, d_eulers,
					BP.d_mdlReal, BP.d_mdlImag, BP.d_mdlWeight,
					BP.maxR, BP.maxR2, BP.padding_factor,
					imgX, imgY, imgX*imgY,
					BP.mdlX, BP.mdlInitY);
			else
				hipLaunchKernelGGL(HIP_KERNEL_NAME(hip_kernel_backproject2D<false>), dim3(imageCount), dim3(BP_2D_BLOCK_SIZE), 0, optStream,
					d_img_real, d_img_imag,
					trans_x, trans_y,
					d_weights, d_Minvsigma2s, d_ctfs,
					translation_num, significant_weight, weight_norm, d_eulers,
					BP.d_mdlReal, BP.d_mdlImag, BP.d_mdlWeight,
					BP.maxR, BP.maxR2, BP.padding_factor,
					imgX, imgY, imgX*imgY,
					BP.mdlX, BP.mdlInitY);
		LAUNCH_HANDLE_ERROR(hipGetLastError());
#elif _SYCL_ENABLED
		if(do_grad)
			if(ctf_premultiplied)
				syclKernels::backproject2D<true, true>(
						imageCount, BP_2D_BLOCK_SIZE,
						projector,
						d_img_real, d_img_imag,
						trans_x, trans_y,
						d_weights, d_Minvsigma2s, d_ctfs,
						translation_num, significant_weight, weight_norm, d_eulers,
						BP.d_mdlReal, BP.d_mdlImag, BP.d_mdlWeight,
						BP.maxR, BP.maxR2, (XFLOAT)BP.padding_factor,
						imgX, imgY, imgX*imgY,
						BP.mdlX, BP.mdlInitY, BP.mdlY, optStream);
			else
				syclKernels::backproject2D<false, true>(
						imageCount, BP_2D_BLOCK_SIZE,
						projector,
						d_img_real, d_img_imag,
						trans_x, trans_y,
						d_weights, d_Minvsigma2s, d_ctfs,
						translation_num, significant_weight, weight_norm, d_eulers,
						BP.d_mdlReal, BP.d_mdlImag, BP.d_mdlWeight,
						BP.maxR, BP.maxR2, (XFLOAT)BP.padding_factor,
						imgX, imgY, imgX*imgY,
						BP.mdlX, BP.mdlInitY, BP.mdlY, optStream);
		else
			if(ctf_premultiplied)
				syclKernels::backproject2D<true, false>(
						imageCount, BP_2D_BLOCK_SIZE,
						projector,
						d_img_real, d_img_imag,
						trans_x, trans_y,
						d_weights, d_Minvsigma2s, d_ctfs,
						translation_num, significant_weight, weight_norm, d_eulers,
						BP.d_mdlReal, BP.d_mdlImag, BP.d_mdlWeight,
						BP.maxR, BP.maxR2, (XFLOAT)BP.padding_factor,
						imgX, imgY, imgX*imgY,
						BP.mdlX, BP.mdlInitY, BP.mdlY, optStream);
			else
				syclKernels::backproject2D<false, false>(
						imageCount, BP_2D_BLOCK_SIZE,
						projector,
						d_img_real, d_img_imag,
						trans_x, trans_y,
						d_weights, d_Minvsigma2s, d_ctfs,
						translation_num, significant_weight, weight_norm, d_eulers,
						BP.d_mdlReal, BP.d_mdlImag, BP.d_mdlWeight,
						BP.maxR, BP.maxR2, (XFLOAT)BP.padding_factor,
						imgX, imgY, imgX*imgY,
						BP.mdlX, BP.mdlInitY, BP.mdlY, optStream);
#else
		if(do_grad)
			if(ctf_premultiplied)
				CpuKernels::backproject2D_SGD<true>(
						imageCount, BP_2D_BLOCK_SIZE,
						projector,
                        d_img_real, d_img_imag,
                        trans_x, trans_y,
                        d_weights, d_Minvsigma2s, d_ctfs,
                        translation_num, significant_weight, weight_norm, d_eulers,
                        BP.d_mdlReal, BP.d_mdlImag, BP.d_mdlWeight,
                        BP.maxR, BP.maxR2, (XFLOAT)BP.padding_factor,
                        (unsigned)imgX, (unsigned)imgY, (unsigned)imgX*imgY,
                        (unsigned)BP.mdlX, BP.mdlInitY, BP.mutexes);
			else
				CpuKernels::backproject2D_SGD<false>(
						imageCount, BP_2D_BLOCK_SIZE,
						projector,
						d_img_real, d_img_imag,
						trans_x, trans_y,
						d_weights, d_Minvsigma2s, d_ctfs,
						translation_num, significant_weight, weight_norm, d_eulers,
						BP.d_mdlReal, BP.d_mdlImag, BP.d_mdlWeight,
						BP.maxR, BP.maxR2, (XFLOAT)BP.padding_factor,
						(unsigned)imgX, (unsigned)imgY, (unsigned)imgX*imgY,
						(unsigned)BP.mdlX, BP.mdlInitY, BP.mutexes);
		else
			if(ctf_premultiplied)
				CpuKernels::backproject2D<true>(
						imageCount, BP_2D_BLOCK_SIZE,
						d_img_real, d_img_imag,
						trans_x, trans_y,
						d_weights, d_Minvsigma2s, d_ctfs,
						translation_num, significant_weight, weight_norm, d_eulers,
						BP.d_mdlReal, BP.d_mdlImag, BP.d_mdlWeight,
						BP.maxR, BP.maxR2, (XFLOAT)BP.padding_factor,
						(unsigned)imgX, (unsigned)imgY, (unsigned)imgX*imgY,
						(unsigned)BP.mdlX, BP.mdlInitY, BP.mutexes);
			else
				CpuKernels::backproject2D<false>(
						imageCount, BP_2D_BLOCK_SIZE,
						d_img_real, d_img_imag,
						trans_x, trans_y,
						d_weights, d_Minvsigma2s, d_ctfs,
						translation_num, significant_weight, weight_norm, d_eulers,
						BP.d_mdlReal, BP.d_mdlImag, BP.d_mdlWeight,
						BP.maxR, BP.maxR2, (XFLOAT)BP.padding_factor,
						(unsigned)imgX, (unsigned)imgY, (unsigned)imgX*imgY,
						(unsigned)BP.mdlX, BP.mdlInitY, BP.mutexes);
#endif
	}
	else
	{
		if(do_grad)
		{
			if(data_is_3D)
#ifdef _CUDA_ENABLED
				if(ctf_premultiplied)
                    cuda_kernel_backproject3D_SGD<true, true><<<imageCount, BP_DATA3D_BLOCK_SIZE, 0, optStream>>>(
                            projector, d_img_real, d_img_imag,
                            trans_x, trans_y, trans_z,
                            d_weights, d_Minvsigma2s, d_ctfs,
                            translation_num, significant_weight, weight_norm, d_eulers,
                            BP.d_mdlReal, BP.d_mdlImag, BP.d_mdlWeight,
                            BP.maxR, BP.maxR2, BP.padding_factor,
                            imgX, imgY, imgZ, imgX * imgY * imgZ,
                            BP.mdlX, BP.mdlY, BP.mdlInitY, BP.mdlInitZ);
				else
                    cuda_kernel_backproject3D_SGD<true, false><<<imageCount, BP_DATA3D_BLOCK_SIZE, 0, optStream>>>(
                            projector, d_img_real, d_img_imag,
                            trans_x, trans_y, trans_z,
                            d_weights, d_Minvsigma2s, d_ctfs,
                            translation_num, significant_weight, weight_norm, d_eulers,
                            BP.d_mdlReal, BP.d_mdlImag, BP.d_mdlWeight,
                            BP.maxR, BP.maxR2, BP.padding_factor,
                            imgX, imgY, imgZ, imgX * imgY * imgZ,
                            BP.mdlX, BP.mdlY, BP.mdlInitY, BP.mdlInitZ);
#elif _HIP_ENABLED
				if(ctf_premultiplied)
                    hipLaunchKernelGGL(HIP_KERNEL_NAME(hip_kernel_backproject3D_SGD<true, true>),dim3(imageCount), dim3(BP_DATA3D_BLOCK_SIZE), 0, optStream,
                            projector, d_img_real, d_img_imag,
                            trans_x, trans_y, trans_z,
                            d_weights, d_Minvsigma2s, d_ctfs,
                            translation_num, significant_weight, weight_norm, d_eulers,
                            BP.d_mdlReal, BP.d_mdlImag, BP.d_mdlWeight,
                            BP.maxR, BP.maxR2, BP.padding_factor,
                            imgX, imgY, imgZ, imgX * imgY * imgZ,
                            BP.mdlX, BP.mdlY, BP.mdlInitY, BP.mdlInitZ);
				else
                    hipLaunchKernelGGL(HIP_KERNEL_NAME(hip_kernel_backproject3D_SGD<true, false>),  dim3(imageCount), dim3(BP_DATA3D_BLOCK_SIZE), 0, optStream,
                            projector, d_img_real, d_img_imag,
                            trans_x, trans_y, trans_z,
                            d_weights, d_Minvsigma2s, d_ctfs,
                            translation_num, significant_weight, weight_norm, d_eulers,
                            BP.d_mdlReal, BP.d_mdlImag, BP.d_mdlWeight,
                            BP.maxR, BP.maxR2, BP.padding_factor,
                            imgX, imgY, imgZ, imgX * imgY * imgZ,
                            BP.mdlX, BP.mdlY, BP.mdlInitY, BP.mdlInitZ);
#elif _SYCL_ENABLED
				if(ctf_premultiplied)
					syclKernels::backproject3D<true, true, true>(imageCount, BP_DATA3D_BLOCK_SIZE,
						projector, d_img_real, d_img_imag,
						trans_x, trans_y, trans_z,
						d_weights, d_Minvsigma2s, d_ctfs,
						translation_num, significant_weight, weight_norm, d_eulers,
						BP.d_mdlReal, BP.d_mdlImag, BP.d_mdlWeight,
						BP.maxR, BP.maxR2, BP.padding_factor,
						imgX, imgY, imgZ, imgX*imgY*imgZ,
						BP.mdlX, BP.mdlY, BP.mdlInitY,  BP.mdlInitZ, BP.mdlXYZ, optStream);
				else
					syclKernels::backproject3D<true, false, true>(imageCount, BP_DATA3D_BLOCK_SIZE,
						projector, d_img_real, d_img_imag,
						trans_x, trans_y, trans_z,
						d_weights, d_Minvsigma2s, d_ctfs,
						translation_num, significant_weight, weight_norm, d_eulers,
						BP.d_mdlReal, BP.d_mdlImag, BP.d_mdlWeight,
						BP.maxR, BP.maxR2, BP.padding_factor,
						imgX, imgY, imgZ, imgX*imgY*imgZ,
						BP.mdlX, BP.mdlY, BP.mdlInitY,  BP.mdlInitZ, BP.mdlXYZ, optStream);
#else
				if(ctf_premultiplied)
					CpuKernels::backproject3D_SGD<true, true>(imageCount, BP_DATA3D_BLOCK_SIZE,
						projector, d_img_real, d_img_imag,
						trans_x, trans_y, trans_z,
						d_weights, d_Minvsigma2s, d_ctfs,
						translation_num, significant_weight, weight_norm, d_eulers,
						BP.d_mdlReal, BP.d_mdlImag, BP.d_mdlWeight,
						BP.maxR, BP.maxR2, BP.padding_factor,
						imgX, imgY, imgZ, (size_t)imgX*(size_t)imgY*(size_t)imgZ,
						BP.mdlX, BP.mdlY, BP.mdlInitY, 	BP.mdlInitZ, BP.mutexes);
				else
					CpuKernels::backproject3D_SGD<true, false>(imageCount, BP_DATA3D_BLOCK_SIZE,
						projector, d_img_real, d_img_imag,
						trans_x, trans_y, trans_z,
						d_weights, d_Minvsigma2s, d_ctfs,
						translation_num, significant_weight, weight_norm, d_eulers,
						BP.d_mdlReal, BP.d_mdlImag, BP.d_mdlWeight,
						BP.maxR, BP.maxR2, BP.padding_factor,
						imgX, imgY, imgZ, (size_t)imgX*(size_t)imgY*(size_t)imgZ,
						BP.mdlX, BP.mdlY, BP.mdlInitY, 	BP.mdlInitZ, BP.mutexes);

#endif
			else
#ifdef _CUDA_ENABLED
		        if(ctf_premultiplied)
				cuda_kernel_backproject3D_SGD<false, true><<<imageCount, BP_REF3D_BLOCK_SIZE, 0, optStream>>>(
			                projector, d_img_real, d_img_imag,
			                trans_x, trans_y, trans_z,
			                d_weights, d_Minvsigma2s, d_ctfs,
			                translation_num, significant_weight, weight_norm, d_eulers,
			                BP.d_mdlReal, BP.d_mdlImag, BP.d_mdlWeight,
			                BP.maxR, BP.maxR2, BP.padding_factor,
			                imgX, imgY, imgZ, imgX * imgY * imgZ,
			                BP.mdlX, BP.mdlY, BP.mdlInitY, BP.mdlInitZ);
			    else
			        cuda_kernel_backproject3D_SGD<false, false><<<imageCount, BP_REF3D_BLOCK_SIZE, 0, optStream>>>(
			                projector, d_img_real, d_img_imag,
			                trans_x, trans_y, trans_z,
			                d_weights, d_Minvsigma2s, d_ctfs,
			                translation_num, significant_weight, weight_norm, d_eulers,
			                BP.d_mdlReal, BP.d_mdlImag, BP.d_mdlWeight,
			                BP.maxR, BP.maxR2, BP.padding_factor,
			                imgX, imgY, imgZ, imgX * imgY * imgZ,
			                BP.mdlX, BP.mdlY, BP.mdlInitY, BP.mdlInitZ);
#elif _HIP_ENABLED
		        if(ctf_premultiplied)
					hipLaunchKernelGGL(HIP_KERNEL_NAME(hip_kernel_backproject3D_SGD<false, true>), dim3(imageCount), dim3(BP_REF3D_BLOCK_SIZE), 0, optStream,
			                projector, d_img_real, d_img_imag,
			                trans_x, trans_y, trans_z,
			                d_weights, d_Minvsigma2s, d_ctfs,
			                translation_num, significant_weight, weight_norm, d_eulers,
			                BP.d_mdlReal, BP.d_mdlImag, BP.d_mdlWeight,
			                BP.maxR, BP.maxR2, BP.padding_factor,
			                imgX, imgY, imgZ, imgX * imgY * imgZ,
			                BP.mdlX, BP.mdlY, BP.mdlInitY, BP.mdlInitZ);
			    else
			        hipLaunchKernelGGL(HIP_KERNEL_NAME(hip_kernel_backproject3D_SGD<false, false>), dim3(imageCount), dim3(BP_REF3D_BLOCK_SIZE), 0, optStream,
			                projector, d_img_real, d_img_imag,
			                trans_x, trans_y, trans_z,
			                d_weights, d_Minvsigma2s, d_ctfs,
			                translation_num, significant_weight, weight_norm, d_eulers,
			                BP.d_mdlReal, BP.d_mdlImag, BP.d_mdlWeight,
			                BP.maxR, BP.maxR2, BP.padding_factor,
			                imgX, imgY, imgZ, imgX * imgY * imgZ,
			                BP.mdlX, BP.mdlY, BP.mdlInitY, BP.mdlInitZ);
#elif _SYCL_ENABLED
				if(ctf_premultiplied)
					syclKernels::backproject3D<false, true, true>(imageCount, BP_REF3D_BLOCK_SIZE,
						projector, d_img_real, d_img_imag,
						trans_x, trans_y, trans_z,
						d_weights, d_Minvsigma2s, d_ctfs,
						translation_num, significant_weight, weight_norm, d_eulers,
						BP.d_mdlReal, BP.d_mdlImag, BP.d_mdlWeight,
						BP.maxR, BP.maxR2, (XFLOAT)BP.padding_factor,
						imgX, imgY, imgZ, imgX*imgY*imgZ,
						BP.mdlX, BP.mdlY, BP.mdlInitY,  BP.mdlInitZ, BP.mdlXYZ, optStream);
				else
					syclKernels::backproject3D<false, false, true>(imageCount, BP_REF3D_BLOCK_SIZE,
						projector, d_img_real, d_img_imag,
						trans_x, trans_y, trans_z,
						d_weights, d_Minvsigma2s, d_ctfs,
						translation_num, significant_weight, weight_norm, d_eulers,
						BP.d_mdlReal, BP.d_mdlImag, BP.d_mdlWeight,
						BP.maxR, BP.maxR2, (XFLOAT)BP.padding_factor,
						imgX, imgY, imgZ, imgX*imgY*imgZ,
						BP.mdlX, BP.mdlY, BP.mdlInitY, BP.mdlInitZ, BP.mdlXYZ, optStream);
#else
				if(ctf_premultiplied)
					CpuKernels::backproject3D_SGD<false, true>(imageCount, BP_REF3D_BLOCK_SIZE,
						projector, d_img_real, d_img_imag,
						trans_x, trans_y, trans_z,
						d_weights, d_Minvsigma2s, d_ctfs,
						translation_num, significant_weight, weight_norm, d_eulers,
						BP.d_mdlReal, BP.d_mdlImag, BP.d_mdlWeight,
						BP.maxR, BP.maxR2, (XFLOAT)BP.padding_factor,
						(unsigned)imgX, (unsigned)imgY, (unsigned)imgZ, (size_t)imgX*(size_t)imgY*(size_t)imgZ,
						(unsigned)BP.mdlX, (unsigned)BP.mdlY, BP.mdlInitY, 	BP.mdlInitZ, BP.mutexes);
				else
					CpuKernels::backproject3D_SGD<false, false>(imageCount, BP_REF3D_BLOCK_SIZE,
						projector, d_img_real, d_img_imag,
						trans_x, trans_y, trans_z,
						d_weights, d_Minvsigma2s, d_ctfs,
						translation_num, significant_weight, weight_norm, d_eulers,
						BP.d_mdlReal, BP.d_mdlImag, BP.d_mdlWeight,
						BP.maxR, BP.maxR2, (XFLOAT)BP.padding_factor,
						(unsigned)imgX, (unsigned)imgY, (unsigned)imgZ, (size_t)imgX*(size_t)imgY*(size_t)imgZ,
						(unsigned)BP.mdlX, (unsigned)BP.mdlY, BP.mdlInitY, 	BP.mdlInitZ, BP.mutexes);
#endif
		}
		else
		{
			if(data_is_3D)
#ifdef _CUDA_ENABLED
				if(ctf_premultiplied)
					cuda_kernel_backproject3D<true, true><<<imageCount,BP_DATA3D_BLOCK_SIZE,0,optStream>>>(
						d_img_real, d_img_imag,
						trans_x, trans_y, trans_z,
						d_weights, d_Minvsigma2s, d_ctfs,
						translation_num, significant_weight, weight_norm, d_eulers,
						BP.d_mdlReal, BP.d_mdlImag, BP.d_mdlWeight,
						BP.maxR, BP.maxR2, BP.padding_factor,
						imgX, imgY, imgZ, imgX*imgY*imgZ,
						BP.mdlX, BP.mdlY, BP.mdlInitY, 	BP.mdlInitZ);
				else
					cuda_kernel_backproject3D<true, false><<<imageCount,BP_DATA3D_BLOCK_SIZE,0,optStream>>>(
						d_img_real, d_img_imag,
						trans_x, trans_y, trans_z,
						d_weights, d_Minvsigma2s, d_ctfs,
						translation_num, significant_weight, weight_norm, d_eulers,
						BP.d_mdlReal, BP.d_mdlImag, BP.d_mdlWeight,
						BP.maxR, BP.maxR2, BP.padding_factor,
						imgX, imgY, imgZ, imgX*imgY*imgZ,
						BP.mdlX, BP.mdlY, BP.mdlInitY, 	BP.mdlInitZ);
#elif _HIP_ENABLED
				if(ctf_premultiplied)
					hipLaunchKernelGGL(HIP_KERNEL_NAME(hip_kernel_backproject3D<true, true>), dim3(imageCount), dim3(BP_DATA3D_BLOCK_SIZE), 0, optStream,
						d_img_real, d_img_imag,
						trans_x, trans_y, trans_z,
						d_weights, d_Minvsigma2s, d_ctfs,
						translation_num, significant_weight, weight_norm, d_eulers,
						BP.d_mdlReal, BP.d_mdlImag, BP.d_mdlWeight,
						BP.maxR, BP.maxR2, BP.padding_factor,
						imgX, imgY, imgZ, imgX*imgY*imgZ,
						BP.mdlX, BP.mdlY, BP.mdlInitY, 	BP.mdlInitZ);
				else
					hipLaunchKernelGGL(HIP_KERNEL_NAME(hip_kernel_backproject3D<true, false>), dim3(imageCount), dim3(BP_DATA3D_BLOCK_SIZE), 0, optStream,
						d_img_real, d_img_imag,
						trans_x, trans_y, trans_z,
						d_weights, d_Minvsigma2s, d_ctfs,
						translation_num, significant_weight, weight_norm, d_eulers,
						BP.d_mdlReal, BP.d_mdlImag, BP.d_mdlWeight,
						BP.maxR, BP.maxR2, BP.padding_factor,
						imgX, imgY, imgZ, imgX*imgY*imgZ,
						BP.mdlX, BP.mdlY, BP.mdlInitY, 	BP.mdlInitZ);
#elif _SYCL_ENABLED
				if(ctf_premultiplied)
					syclKernels::backproject3D<true, true, false>(imageCount,BP_DATA3D_BLOCK_SIZE,
						projector,
						d_img_real, d_img_imag,
						trans_x, trans_y, trans_z,
						d_weights, d_Minvsigma2s, d_ctfs,
						translation_num, significant_weight, weight_norm, d_eulers,
						BP.d_mdlReal, BP.d_mdlImag, BP.d_mdlWeight,
						BP.maxR, BP.maxR2, (XFLOAT)BP.padding_factor,
						imgX, imgY, imgZ, imgX*imgY*imgZ,
						BP.mdlX, BP.mdlY, BP.mdlInitY, BP.mdlInitZ, BP.mdlXYZ, optStream);
				else
					syclKernels::backproject3D<true, false, false>(imageCount,BP_DATA3D_BLOCK_SIZE,
						projector,
						d_img_real, d_img_imag,
						trans_x, trans_y, trans_z,
						d_weights, d_Minvsigma2s, d_ctfs,
						translation_num, significant_weight, weight_norm, d_eulers,
						BP.d_mdlReal, BP.d_mdlImag, BP.d_mdlWeight,
						BP.maxR, BP.maxR2, (XFLOAT)BP.padding_factor,
						imgX, imgY, imgZ, imgX*imgY*imgZ,
						BP.mdlX, BP.mdlY, BP.mdlInitY, BP.mdlInitZ, BP.mdlXYZ, optStream);
#else
			    if(ctf_premultiplied)
					CpuKernels::backproject3D<true, true>(imageCount,BP_DATA3D_BLOCK_SIZE,
						d_img_real, d_img_imag,
						trans_x, trans_y, trans_z,
						d_weights, d_Minvsigma2s, d_ctfs,
						translation_num, significant_weight, weight_norm, d_eulers,
						BP.d_mdlReal, BP.d_mdlImag, BP.d_mdlWeight,
						BP.maxR, BP.maxR2, (XFLOAT)BP.padding_factor,
						(unsigned)imgX, (unsigned)imgY, (unsigned)imgZ, (size_t)imgX*(size_t)imgY*(size_t)imgZ,
						(unsigned)BP.mdlX, (unsigned)BP.mdlY, BP.mdlInitY, 	BP.mdlInitZ, BP.mutexes);
			    else
					CpuKernels::backproject3D<true, false>(imageCount,BP_DATA3D_BLOCK_SIZE,
						d_img_real, d_img_imag,
						trans_x, trans_y, trans_z,
						d_weights, d_Minvsigma2s, d_ctfs,
						translation_num, significant_weight, weight_norm, d_eulers,
						BP.d_mdlReal, BP.d_mdlImag, BP.d_mdlWeight,
						BP.maxR, BP.maxR2, (XFLOAT)BP.padding_factor,
						(unsigned)imgX, (unsigned)imgY, (unsigned)imgZ, (size_t)imgX*(size_t)imgY*(size_t)imgZ,
						(unsigned)BP.mdlX, (unsigned)BP.mdlY, BP.mdlInitY, 	BP.mdlInitZ, BP.mutexes);

#endif
			else
#ifdef _CUDA_ENABLED
			    if (!accUseOrigBackprojectKernel() &&
					imageCount <= ACC_TILED_MAX_ORIENTATIONS && translation_num <= ACC_TILED_MAX_TRANSLATIONS)
				{
					// K2: pixel-tiled variant (see cuda_kernel_backproject3D_tiled)
					if (imageCount > 0)
					{
						dim3 grid((imgX*imgY + BP_TILED_BLOCK_SIZE - 1) / BP_TILED_BLOCK_SIZE, imageCount);
						size_t smem = 3*translation_num*sizeof(XFLOAT);
						// BB7: warp-aggregated scatter (RELION_BB7_BPAGG=0 = per-pixel atomics)
						static const bool bb7_requested = !(std::getenv("RELION_BB7_BPAGG") != nullptr && std::getenv("RELION_BB7_BPAGG")[0] == '0');
						// Keep the Pascal path on the scalar tiled kernel, including when BP8 was requested.
						const bool bb7 = relion_cuda::allowsVoltaPaths(cudaComputeMajor) && bb7_requested;
						// BP8: orientation-looped kernel with a shared-memory voxel accumulator (RELION_BP8=0 = BB7/K2 kernel)
						static const bool bp8 = !(std::getenv("RELION_BP8") != nullptr && std::getenv("RELION_BP8")[0] == '0');
						static_assert(i86tab::kBp8MaxT == BP8_CAP_PAIRS, "i86tab::kBp8MaxT must equal BP8_CAP_PAIRS");
						// I88: BP8 stages a round's significant pairs in BP8_CAP_PAIRS shared slots; with more translations than
						// that, one orientation alone can exceed them (out-of-bounds shared stores). Such calls take BB7.
						if (bp8 && bb7 && translation_num <= BP8_CAP_PAIRS)
						{
							// Testbed capture of one call's inputs (RELION_BP8_DUMP=<file>, RELION_BP8_DUMP_AT=<call index>)
							static const char *dumpf = std::getenv("RELION_BP8_DUMP");
							if (dumpf)
							{
								static std::atomic<long> ncall(0);
								static const long at = std::getenv("RELION_BP8_DUMP_AT") ? atol(std::getenv("RELION_BP8_DUMP_AT")) : 1000;
								static const long ndump = std::getenv("RELION_BP8_DUMP_N") ? atol(std::getenv("RELION_BP8_DUMP_N")) : 1;
								static const long step = std::getenv("RELION_BP8_DUMP_STEP") ? atol(std::getenv("RELION_BP8_DUMP_STEP")) : 97;
								const long icall = ncall++;
								if (icall >= at && (icall - at) % step == 0 && (icall - at) / step < ndump)
								{
									cudaStreamSynchronize(optStream);
									const size_t np = (size_t)imgX*imgY, nw = (size_t)imageCount*translation_num;
									std::vector<XFLOAT> h(np*4 + 2*translation_num + nw + 9*imageCount);
									size_t o = 0;
									cudaMemcpy(&h[o], d_img_real, np*4, cudaMemcpyDeviceToHost); o += np;
									cudaMemcpy(&h[o], d_img_imag, np*4, cudaMemcpyDeviceToHost); o += np;
									cudaMemcpy(&h[o], d_Minvsigma2s, np*4, cudaMemcpyDeviceToHost); o += np;
									cudaMemcpy(&h[o], d_ctfs, np*4, cudaMemcpyDeviceToHost); o += np;
									cudaMemcpy(&h[o], trans_x, translation_num*4, cudaMemcpyDeviceToHost); o += translation_num;
									cudaMemcpy(&h[o], trans_y, translation_num*4, cudaMemcpyDeviceToHost); o += translation_num;
									cudaMemcpy(&h[o], d_weights, nw*4, cudaMemcpyDeviceToHost); o += nw;
									cudaMemcpy(&h[o], d_eulers, 9*imageCount*4, cudaMemcpyDeviceToHost); o += 9*imageCount;
									const std::string fname = ndump > 1 ? std::string(dumpf) + "." + std::to_string((icall - at) / step) : std::string(dumpf);
									FILE *f = fopen(fname.c_str(), "wb");
									long hdr[12] = { imgX, imgY, (long)translation_num, (long)imageCount, BP.maxR2, (long)BP.mdlX, (long)BP.mdlY, (long)BP.mdlZ,
									                 (long)BP.mdlInitY, (long)BP.mdlInitZ, (long)ctf_premultiplied, 0 };
									float sc[3] = { (float)significant_weight, (float)weight_norm, (float)BP.padding_factor };
									fwrite(hdr, sizeof(long), 12, f); fwrite(sc, 4, 3, f); fwrite(h.data(), 4, h.size(), f); fclose(f);
									std::fprintf(stderr, " BP8 dump written: %s\n", fname.c_str());
								}
							}
							// Orientation ranges (gridDim.y). H13: split only when the pixel blocks alone cannot fill the GPU.
							// Several worker threads launch back-projections concurrently, so a call whose pixel blocks already
							// cover the resident capacity gains nothing from more blocks, and every range repeats the round
							// set-up and restarts the voxel-cell merging (local searches: 3 -> 1 range = -1.5 s on FIX-BG-L3).
							// Small images with many orientations (broad early iterations: 25 pixel blocks, hundreds of
							// orientations) get about four waves, at least 8 orientations per range, at most 16 ranges.
							// RELION_BP8_SPLIT=<n> forces n ranges; RELION_H13_BP8POLICY=0 restores min(4, 600/pixel blocks).
							static const int bp8_split_env = std::getenv("RELION_BP8_SPLIT") ? atoi(std::getenv("RELION_BP8_SPLIT")) : 0;
							static const bool h13_policy = !(std::getenv("RELION_H13_BP8POLICY") != nullptr && std::getenv("RELION_H13_BP8POLICY")[0] == '0');
							const unsigned npxb = (imgX*imgY + BP8_THREADS - 1) / BP8_THREADS;
							unsigned ny;
							if (bp8_split_env > 0)
								ny = (unsigned)bp8_split_env;
							else if (h13_policy)
							{
								static const unsigned resident = [] {
									int dev = 0, nsm = 1, bps = 1;
									cudaGetDevice(&dev);
									cudaDeviceGetAttribute(&nsm, cudaDevAttrMultiProcessorCount, dev);
									cudaOccupancyMaxActiveBlocksPerMultiprocessor(&bps, cuda_kernel_backproject3D_bp8<false>, BP8_THREADS, 0);
									return (unsigned)std::max(1, nsm * std::max(1, bps));
								}();
								if (npxb >= resident)
									ny = 1;
								else
								{
									ny = std::min(16u, (4u * resident + npxb - 1) / npxb);
									ny = std::min(ny, (unsigned)std::max(1ul, imageCount / 8));
								}
							}
							else
								ny = (unsigned)std::max(1ul, std::min(4ul, (600ul + npxb - 1) / npxb));
							if (ny > imageCount) ny = std::max(1ul, imageCount);
							if (ny < 1) ny = 1;
							const dim3 nblk(npxb, ny);
							// I86-S2: translated-image table of this image, built by storeWeightedSums (i86_shift_table.cuh)
							const i86tab::Ctx &tc = i86tab::ctx();
							const bool tc_same = tc.T == translation_num && tc.np == (unsigned long)imgX*imgY &&
									tc.src_bp == d_img_real && tc.trans_x == trans_x;
							if (tc.bp_col && tc_same)
							{
								// I86 slice 6: per-thread translated column in dynamic shared memory (BP.cuh TAB = 3); in check
								// mode it is compared bitwise with the bp table (tc.bp and tc.chk set)
								const size_t colsm = (size_t)translation_num * BP8_THREADS * sizeof(float2);
								const bool pack = i86tab::bp8Col() == 2;
								// H13 orientation ranges with this kernel's occupancy (its shared memory depends on T)
								unsigned nyc = ny;
								if (bp8_split_env <= 0 && h13_policy)
								{
									int dev = 0, nsm = 1, bps = 1;
									cudaGetDevice(&dev);
									cudaDeviceGetAttribute(&nsm, cudaDevAttrMultiProcessorCount, dev);
									cudaOccupancyMaxActiveBlocksPerMultiprocessor(&bps, pack ? cuda_kernel_backproject3D_bp8<false, 3, true> :
											cuda_kernel_backproject3D_bp8<false, 3, false>, BP8_THREADS, colsm);
									const unsigned res_c = (unsigned)std::max(1, nsm * std::max(1, bps));
									nyc = 1;
									if (npxb < res_c)
									{
										nyc = std::min(16u, (4u * res_c + npxb - 1) / npxb);
										nyc = std::min(nyc, (unsigned)std::max(1ul, imageCount / 8));
									}
									if (nyc > imageCount) nyc = std::max(1ul, imageCount);
									if (nyc < 1) nyc = 1;
								}
								const dim3 nblkc(npxb, nyc);
#define I86_BP8_COL_LAUNCH(PREM, PACK) \
								cuda_kernel_backproject3D_bp8<PREM, 3, PACK><<<nblkc,BP8_THREADS,colsm,optStream>>>( \
									d_img_real, d_img_imag, trans_x, trans_y, \
									d_weights, d_Minvsigma2s, d_ctfs, \
									(unsigned)translation_num, (unsigned)imageCount, significant_weight, weight_norm, d_eulers, \
									BP.d_mdlReal, BP.d_mdlImag, BP.d_mdlWeight, \
									BP.maxR2, BP.padding_factor, \
									imgX, imgY, imgX*imgY, \
									BP.mdlX, BP.mdlY, BP.mdlInitY, BP.mdlInitZ, tc.bp, tc.chk)
								if (ctf_premultiplied) { if (pack) I86_BP8_COL_LAUNCH(true, true); else I86_BP8_COL_LAUNCH(true, false); }
								else                   { if (pack) I86_BP8_COL_LAUNCH(false, true); else I86_BP8_COL_LAUNCH(false, false); }
#undef I86_BP8_COL_LAUNCH
							}
							else if (tc.bp != nullptr && tc_same)
							{
#define I86_BP8_TAB_LAUNCH(PREM, TABMODE, CHK) \
								cuda_kernel_backproject3D_bp8<PREM, TABMODE><<<nblk,BP8_THREADS,0,optStream>>>( \
									d_img_real, d_img_imag, trans_x, trans_y, \
									d_weights, d_Minvsigma2s, d_ctfs, \
									(unsigned)translation_num, (unsigned)imageCount, significant_weight, weight_norm, d_eulers, \
									BP.d_mdlReal, BP.d_mdlImag, BP.d_mdlWeight, \
									BP.maxR2, BP.padding_factor, \
									imgX, imgY, imgX*imgY, \
									BP.mdlX, BP.mdlY, BP.mdlInitY, BP.mdlInitZ, tc.bp, CHK)
								if (tc.chk != nullptr)
								{
									if (ctf_premultiplied) I86_BP8_TAB_LAUNCH(true, 2, tc.chk);
									else                   I86_BP8_TAB_LAUNCH(false, 2, tc.chk);
								}
								else
								{
									if (ctf_premultiplied) I86_BP8_TAB_LAUNCH(true, 1, nullptr);
									else                   I86_BP8_TAB_LAUNCH(false, 1, nullptr);
								}
#undef I86_BP8_TAB_LAUNCH
							}
							else if(ctf_premultiplied)
								cuda_kernel_backproject3D_bp8<true><<<nblk,BP8_THREADS,0,optStream>>>(
									d_img_real, d_img_imag, trans_x, trans_y,
									d_weights, d_Minvsigma2s, d_ctfs,
									(unsigned)translation_num, (unsigned)imageCount, significant_weight, weight_norm, d_eulers,
									BP.d_mdlReal, BP.d_mdlImag, BP.d_mdlWeight,
									BP.maxR2, BP.padding_factor,
									imgX, imgY, imgX*imgY,
									BP.mdlX, BP.mdlY, BP.mdlInitY, BP.mdlInitZ);
							else
								cuda_kernel_backproject3D_bp8<false><<<nblk,BP8_THREADS,0,optStream>>>(
									d_img_real, d_img_imag, trans_x, trans_y,
									d_weights, d_Minvsigma2s, d_ctfs,
									(unsigned)translation_num, (unsigned)imageCount, significant_weight, weight_norm, d_eulers,
									BP.d_mdlReal, BP.d_mdlImag, BP.d_mdlWeight,
									BP.maxR2, BP.padding_factor,
									imgX, imgY, imgX*imgY,
									BP.mdlX, BP.mdlY, BP.mdlInitY, BP.mdlInitZ);
						}
						else if (bb7 && (BP_TILED_BLOCK_SIZE % 32) == 0)
						{
							if(ctf_premultiplied)
								cuda_kernel_backproject3D_tiled<true, BP_TILED_BLOCK_SIZE, true><<<grid,BP_TILED_BLOCK_SIZE,smem,optStream>>>(
									d_img_real, d_img_imag, trans_x, trans_y,
									d_weights, d_Minvsigma2s, d_ctfs,
									translation_num, significant_weight, weight_norm, d_eulers,
									BP.d_mdlReal, BP.d_mdlImag, BP.d_mdlWeight,
									BP.maxR2, BP.padding_factor,
									imgX, imgY, imgX*imgY,
									BP.mdlX, BP.mdlY, BP.mdlInitY, BP.mdlInitZ);
							else
								cuda_kernel_backproject3D_tiled<false, BP_TILED_BLOCK_SIZE, true><<<grid,BP_TILED_BLOCK_SIZE,smem,optStream>>>(
									d_img_real, d_img_imag, trans_x, trans_y,
									d_weights, d_Minvsigma2s, d_ctfs,
									translation_num, significant_weight, weight_norm, d_eulers,
									BP.d_mdlReal, BP.d_mdlImag, BP.d_mdlWeight,
									BP.maxR2, BP.padding_factor,
									imgX, imgY, imgX*imgY,
									BP.mdlX, BP.mdlY, BP.mdlInitY, BP.mdlInitZ);
						}
						else if(ctf_premultiplied)
							cuda_kernel_backproject3D_tiled<true, BP_TILED_BLOCK_SIZE><<<grid,BP_TILED_BLOCK_SIZE,smem,optStream>>>(
								d_img_real, d_img_imag, trans_x, trans_y,
								d_weights, d_Minvsigma2s, d_ctfs,
								translation_num, significant_weight, weight_norm, d_eulers,
								BP.d_mdlReal, BP.d_mdlImag, BP.d_mdlWeight,
								BP.maxR2, BP.padding_factor,
								imgX, imgY, imgX*imgY,
								BP.mdlX, BP.mdlY, BP.mdlInitY, BP.mdlInitZ);
						else
							cuda_kernel_backproject3D_tiled<false, BP_TILED_BLOCK_SIZE><<<grid,BP_TILED_BLOCK_SIZE,smem,optStream>>>(
								d_img_real, d_img_imag, trans_x, trans_y,
								d_weights, d_Minvsigma2s, d_ctfs,
								translation_num, significant_weight, weight_norm, d_eulers,
								BP.d_mdlReal, BP.d_mdlImag, BP.d_mdlWeight,
								BP.maxR2, BP.padding_factor,
								imgX, imgY, imgX*imgY,
								BP.mdlX, BP.mdlY, BP.mdlInitY, BP.mdlInitZ);
					}
				}
			    else if(ctf_premultiplied)
					cuda_kernel_backproject3D<false, true><<<imageCount,BP_REF3D_BLOCK_SIZE,0,optStream>>>(
						d_img_real, d_img_imag,
						trans_x, trans_y, trans_z,
						d_weights, d_Minvsigma2s, d_ctfs,
						translation_num, significant_weight, weight_norm, d_eulers,
						BP.d_mdlReal, BP.d_mdlImag, BP.d_mdlWeight,
						BP.maxR, BP.maxR2, BP.padding_factor,
						imgX, imgY, imgZ, imgX*imgY*imgZ,
						BP.mdlX, BP.mdlY, BP.mdlInitY, 	BP.mdlInitZ);
			    else
					cuda_kernel_backproject3D<false, false><<<imageCount,BP_REF3D_BLOCK_SIZE,0,optStream>>>(
						d_img_real, d_img_imag,
						trans_x, trans_y, trans_z,
						d_weights, d_Minvsigma2s, d_ctfs,
						translation_num, significant_weight, weight_norm, d_eulers,
						BP.d_mdlReal, BP.d_mdlImag, BP.d_mdlWeight,
						BP.maxR, BP.maxR2, BP.padding_factor,
						imgX, imgY, imgZ, imgX*imgY*imgZ,
						BP.mdlX, BP.mdlY, BP.mdlInitY, 	BP.mdlInitZ);
#elif _HIP_ENABLED
			    if(ctf_premultiplied)
					hipLaunchKernelGGL(HIP_KERNEL_NAME(hip_kernel_backproject3D<false, true>), dim3(imageCount), dim3(BP_REF3D_BLOCK_SIZE), 0, optStream,
						d_img_real, d_img_imag,
						trans_x, trans_y, trans_z,
						d_weights, d_Minvsigma2s, d_ctfs,
						translation_num, significant_weight, weight_norm, d_eulers,
						BP.d_mdlReal, BP.d_mdlImag, BP.d_mdlWeight,
						BP.maxR, BP.maxR2, BP.padding_factor,
						imgX, imgY, imgZ, imgX*imgY*imgZ,
						BP.mdlX, BP.mdlY, BP.mdlInitY, 	BP.mdlInitZ);
			    else
					hipLaunchKernelGGL(HIP_KERNEL_NAME(hip_kernel_backproject3D<false, false>), dim3(imageCount), dim3(BP_REF3D_BLOCK_SIZE), 0, optStream,
						d_img_real, d_img_imag,
						trans_x, trans_y, trans_z,
						d_weights, d_Minvsigma2s, d_ctfs,
						translation_num, significant_weight, weight_norm, d_eulers,
						BP.d_mdlReal, BP.d_mdlImag, BP.d_mdlWeight,
						BP.maxR, BP.maxR2, BP.padding_factor,
						imgX, imgY, imgZ, imgX*imgY*imgZ,
						BP.mdlX, BP.mdlY, BP.mdlInitY, 	BP.mdlInitZ);
#elif _SYCL_ENABLED
				if(ctf_premultiplied)
					syclKernels::backproject3D<false, true, false>(imageCount, BP_REF3D_BLOCK_SIZE,
						projector,
						d_img_real, d_img_imag,
						trans_x, trans_y, trans_z,
						d_weights, d_Minvsigma2s, d_ctfs,
						translation_num, significant_weight, weight_norm, d_eulers,
						BP.d_mdlReal, BP.d_mdlImag, BP.d_mdlWeight,
						BP.maxR, BP.maxR2, (XFLOAT)BP.padding_factor,
						imgX, imgY, imgZ, imgX*imgY*imgZ,
						BP.mdlX, BP.mdlY, BP.mdlInitY, BP.mdlInitZ, BP.mdlXYZ, optStream);
				else
					syclKernels::backproject3D<false, false, false>(imageCount, BP_REF3D_BLOCK_SIZE,
						projector,
						d_img_real, d_img_imag,
						trans_x, trans_y, trans_z,
						d_weights, d_Minvsigma2s, d_ctfs,
						translation_num, significant_weight, weight_norm, d_eulers,
						BP.d_mdlReal, BP.d_mdlImag, BP.d_mdlWeight,
						BP.maxR, BP.maxR2, (XFLOAT)BP.padding_factor,
						imgX, imgY, imgZ, imgX*imgY*imgZ,
						BP.mdlX, BP.mdlY, BP.mdlInitY, BP.mdlInitZ, BP.mdlXYZ, optStream);
#else
			if(ctf_premultiplied)
				CpuKernels::backprojectRef3D<true>(imageCount,
					d_img_real, d_img_imag,
					trans_x, trans_y,
					d_weights, d_Minvsigma2s, d_ctfs,
					translation_num, significant_weight, weight_norm, d_eulers,
					BP.d_mdlReal, BP.d_mdlImag, BP.d_mdlWeight,
					BP.maxR, BP.maxR2, (XFLOAT)BP.padding_factor,
					(unsigned)imgX, (unsigned)imgY, (unsigned)imgZ, (size_t)imgX*(size_t)imgY*(size_t)imgZ,
					(unsigned)BP.mdlX, (unsigned)BP.mdlY, BP.mdlInitY, 	BP.mdlInitZ, BP.mutexes);
			else
				CpuKernels::backprojectRef3D<false>(imageCount,
					d_img_real, d_img_imag,
					trans_x, trans_y,
					d_weights, d_Minvsigma2s, d_ctfs,
					translation_num, significant_weight, weight_norm, d_eulers,
					BP.d_mdlReal, BP.d_mdlImag, BP.d_mdlWeight,
					BP.maxR, BP.maxR2, (XFLOAT)BP.padding_factor,
					(unsigned)imgX, (unsigned)imgY, (unsigned)imgZ, (size_t)imgX*(size_t)imgY*(size_t)imgZ,
					(unsigned)BP.mdlX, (unsigned)BP.mdlY, BP.mdlInitY, 	BP.mdlInitZ, BP.mutexes);
#endif
		} // do_grad is false
	#ifdef _CUDA_ENABLED
		LAUNCH_HANDLE_ERROR(cudaGetLastError());
	#elif _HIP_ENABLED
		LAUNCH_HANDLE_ERROR(hipGetLastError());
	#endif
	}
}

#define WEIGHT_MAP_BLOCK_SIZE 512

void mapAllWeightsToMweights(
		unsigned long * d_iorient, //projectorPlan.iorientclasses
		XFLOAT * d_allweights, //allWeights
		XFLOAT * d_mweights, //Mweight
		unsigned long orientation_num, //projectorPlan.orientation_num
		unsigned long translation_num, //translation_num
		deviceStream_t stream
		)
{
	size_t combinations = orientation_num*translation_num;
	int grid_size = ceil((float)(combinations)/(float)WEIGHT_MAP_BLOCK_SIZE);
#ifdef _CUDA_ENABLED
	static const bool a2wk = [] { const char *e = std::getenv("RELION_A2_WKERN"); return !(e != nullptr && e[0] == '0'); }();
	if (a2wk && combinations < (size_t)INT_MAX)
	{
		// A2 slice 2b-2: same copy, 32-bit index math (RELION_A2_WKERN=0 = original kernel)
		cuda_kernel_allweights_to_mweights_u32<<< (unsigned)((combinations + 255) / 256), 256, 0, stream >>>(
				d_iorient, d_allweights, d_mweights, (unsigned int)orientation_num, (unsigned int)translation_num);
		LAUNCH_HANDLE_ERROR(cudaGetLastError());
		return;
	}
	cuda_kernel_allweights_to_mweights<<< grid_size, WEIGHT_MAP_BLOCK_SIZE, 0, stream >>>(
			d_iorient,
			d_allweights,
			d_mweights,
			orientation_num,
			translation_num,
			WEIGHT_MAP_BLOCK_SIZE);
	LAUNCH_HANDLE_ERROR(cudaGetLastError());
#elif _HIP_ENABLED
	hipLaunchKernelGGL(HIP_KERNEL_NAME(hip_kernel_allweights_to_mweights), dim3(grid_size), dim3(WEIGHT_MAP_BLOCK_SIZE), 0, stream,
			d_iorient,
			d_allweights,
			d_mweights,
			orientation_num,
			translation_num,
			WEIGHT_MAP_BLOCK_SIZE);
	LAUNCH_HANDLE_ERROR(hipGetLastError());
#elif defined(_SYCL_ENABLED) && defined(USE_ONEDPL)
	syclGpuKernels::sycl_kernel_allweights_to_mweights(
			d_iorient,
			d_allweights,
			d_mweights,
			orientation_num,
			translation_num,
			WEIGHT_MAP_BLOCK_SIZE, stream);
#else
	for (size_t i=0; i < combinations; i++)
		d_mweights[d_iorient[i/translation_num] * translation_num + i%translation_num] =
			d_allweights[i/translation_num * translation_num + i%translation_num];
			// TODO - isn't this just d_allweights[idx + idx%translation_num]?   Really?
#endif
}

void runDiff2KernelCoarse(
		AccProjectorKernel &projector,
		XFLOAT *trans_x,
		XFLOAT *trans_y,
		XFLOAT *trans_z,
		XFLOAT *corr_img,
		XFLOAT *Fimg_real,
		XFLOAT *Fimg_imag,
		XFLOAT *d_eulers,
		XFLOAT *diff2s,
		XFLOAT local_sqrtXi2,
		long unsigned orientation_num,
		long unsigned translation_num,
		long unsigned image_size,
		deviceStream_t stream,
		bool do_CC,
		bool data_is_3D,
		XFLOAT *d2c_scratch,
		const unsigned *act_list,
		int act_n)
{
	const long unsigned blocks3D = (data_is_3D? D2C_BLOCK_SIZE_DATA3D : D2C_BLOCK_SIZE_REF3D);

#ifdef _CUDA_ENABLED
	// Register-tiled coarse kernel (3D reference, 2D data). RELION_D2C_IMPL=0 selects the original kernel.
	if (!do_CC && projector.mdlZ != 0 && !data_is_3D && d2c_scratch != nullptr && d2c_tiled::impl() > 0)
	{
		XFLOAT *d_check = nullptr;
		size_t ncheck = (size_t)orientation_num * translation_num;
		if (d2c_tiled::dbgMode())
		{
			// tuning only: time the (partial) tiled kernel on a throw-away buffer, then compute the real result with the original kernel
			XFLOAT *d_tmp = nullptr;
			HANDLE_ERROR(cudaMalloc((void**)&d_tmp, ncheck * sizeof(XFLOAT)));
			d2c_tiled::run(d2c_scratch, projector, trans_x, trans_y, corr_img, Fimg_real, Fimg_imag, d_eulers, d_tmp,
				orientation_num, translation_num, image_size, stream);
			HANDLE_ERROR(cudaStreamSynchronize(stream));
			HANDLE_ERROR(cudaFree(d_tmp));
			runDiff2KernelCoarse(projector, trans_x, trans_y, trans_z, corr_img, Fimg_real, Fimg_imag, d_eulers,
					diff2s, local_sqrtXi2, orientation_num, translation_num, image_size, stream, do_CC, data_is_3D, nullptr);
			return;
		}
		if (d2c_tiled::checkMode())
		{
			DEBUG_HANDLE_ERROR(cudaMalloc((void**)&d_check, ncheck * sizeof(XFLOAT)));
			DEBUG_HANDLE_ERROR(cudaMemcpyAsync(d_check, diff2s, ncheck * sizeof(XFLOAT), cudaMemcpyDeviceToDevice, stream));
			runDiff2KernelCoarse(projector, trans_x, trans_y, trans_z, corr_img, Fimg_real, Fimg_imag, d_eulers,
					d_check, local_sqrtXi2, orientation_num, translation_num, image_size, stream, do_CC, data_is_3D, nullptr);
		}
		// I93-P1 check mode (RELION_I93_D2CACT=2): the stock tiled kernel on a copy of the pre-initialised scores
		// (a second stock run gives the split-K atomic-order floor of the same call)
		XFLOAT *d_i93 = nullptr;
		if (act_list != nullptr && i93act::d2cMode() == 2 && d_check == nullptr)
		{
			DEBUG_HANDLE_ERROR(cudaMalloc((void**)&d_i93, 2 * ncheck * sizeof(XFLOAT)));
			DEBUG_HANDLE_ERROR(cudaMemcpyAsync(d_i93, diff2s, ncheck * sizeof(XFLOAT), cudaMemcpyDeviceToDevice, stream));
			DEBUG_HANDLE_ERROR(cudaMemcpyAsync(d_i93 + ncheck, diff2s, ncheck * sizeof(XFLOAT), cudaMemcpyDeviceToDevice, stream));
			d2c_tiled::run(d2c_scratch, projector, trans_x, trans_y, corr_img, Fimg_real, Fimg_imag, d_eulers, d_i93,
					orientation_num, translation_num, image_size, stream);
			d2c_tiled::run(d2c_scratch, projector, trans_x, trans_y, corr_img, Fimg_real, Fimg_imag, d_eulers, d_i93 + ncheck,
					orientation_num, translation_num, image_size, stream);
		}
		if (d2c_tiled::run(d2c_scratch, projector, trans_x, trans_y, corr_img, Fimg_real, Fimg_imag, d_eulers, diff2s,
				orientation_num, translation_num, image_size, stream, act_list, act_n))
		{
			LAUNCH_HANDLE_ERROR(cudaGetLastError());
			if (d_check)
			{
				d2c_tiled::compare(d_check, diff2s, ncheck, stream);
				DEBUG_HANDLE_ERROR(cudaFree(d_check));
			}
			if (d_i93)
			{
				i93act::compare(d_i93, diff2s, ncheck, stream);
				i93act::compare(d_i93, d_i93 + ncheck, ncheck, stream, true);
				DEBUG_HANDLE_ERROR(cudaFree(d_i93));
			}
			return;
		}
		if (d_i93)
			DEBUG_HANDLE_ERROR(cudaFree(d_i93));
		if (d_check)
			DEBUG_HANDLE_ERROR(cudaFree(d_check));
	}
#endif

	if(!do_CC)
	{
		if(projector.mdlZ!=0)
		{
#ifdef _SYCL_ENABLED
			assert(translation_num <= blocks3D);

			long unsigned rest = orientation_num % blocks3D;
			long unsigned even_orientation_num = orientation_num - rest;

			if (even_orientation_num)
			{
				if (data_is_3D)
				{
					unsigned long grid_size = (D2C_EULERS_PER_BLOCK_DATA3D == 1) ? orientation_num : even_orientation_num/(unsigned long)D2C_EULERS_PER_BLOCK_DATA3D;
					AccUtilities::diff2_coarse<true,true, D2C_BLOCK_SIZE_DATA3D, D2C_EULERS_PER_BLOCK_DATA3D, PREFETCH_FRACTION_3D>(
						grid_size,
						D2C_BLOCK_SIZE_DATA3D,
						d_eulers,
						trans_x,
						trans_y,
						trans_z,
						Fimg_real,
						Fimg_imag,
						projector,
						corr_img,
						diff2s,
						translation_num,
						image_size,
						stream);
				}
				else
				{
					unsigned long grid_size = (D2C_EULERS_PER_BLOCK_REF3D == 1) ? orientation_num : even_orientation_num/(unsigned long)D2C_EULERS_PER_BLOCK_REF3D;
					AccUtilities::diff2_coarse<true,false, D2C_BLOCK_SIZE_REF3D, D2C_EULERS_PER_BLOCK_REF3D, PREFETCH_FRACTION_3D>(
						grid_size,
						D2C_BLOCK_SIZE_REF3D,
						d_eulers,
						trans_x,
						trans_y,
						trans_z,
						Fimg_real,
						Fimg_imag,
						projector,
						corr_img,
						diff2s,
						translation_num,
						image_size,
						stream);
				}
			}

			if (rest)
			{
				if (data_is_3D && D2C_EULERS_PER_BLOCK_DATA3D != 1)
					AccUtilities::diff2_coarse<true,true, D2C_BLOCK_SIZE_DATA3D, 1, PREFETCH_FRACTION_3D>(
						rest,
						D2C_BLOCK_SIZE_DATA3D,
						&d_eulers[9*even_orientation_num],
						trans_x,
						trans_y,
						trans_z,
						Fimg_real,
						Fimg_imag,
						projector,
						corr_img,
						&diff2s[translation_num*even_orientation_num],
						translation_num,
						image_size,
						stream);
				else if (!data_is_3D && D2C_EULERS_PER_BLOCK_REF3D != 1)
					AccUtilities::diff2_coarse<true,false, D2C_BLOCK_SIZE_REF3D, 1, PREFETCH_FRACTION_3D>(
						rest,
						D2C_BLOCK_SIZE_REF3D,
						&d_eulers[9*even_orientation_num],
						trans_x,
						trans_y,
						trans_z,
						Fimg_real,
						Fimg_imag,
						projector,
						corr_img,
						&diff2s[translation_num*even_orientation_num],
						translation_num,
						image_size,
						stream);
			}
#else
#ifdef ACC_DOUBLE_PRECISION
			if (translation_num > blocks3D*4)
				CRITICAL(ERR_TRANSLIM);
#else
			if (translation_num > blocks3D*8)
				CRITICAL(ERR_TRANSLIM);
#endif

			long unsigned rest = orientation_num % blocks3D;
			long unsigned even_orientation_num = orientation_num - rest;
// TODO - find a more compact way to represent these combinations resulting in
// a single call to diff2_course?
			if (translation_num <= blocks3D)
			{
				if (even_orientation_num != 0)
				{
					if(data_is_3D)
						AccUtilities::diff2_coarse<true,true, D2C_BLOCK_SIZE_DATA3D, D2C_EULERS_PER_BLOCK_DATA3D, 4>(
							even_orientation_num/(unsigned long)D2C_EULERS_PER_BLOCK_DATA3D,
							D2C_BLOCK_SIZE_DATA3D,
							d_eulers,
							trans_x,
							trans_y,
							trans_z,
							Fimg_real,
							Fimg_imag,
							projector,
							corr_img,
							diff2s,
							translation_num,
							image_size,
							stream);
					else
						AccUtilities::diff2_coarse<true,false, D2C_BLOCK_SIZE_REF3D, D2C_EULERS_PER_BLOCK_REF3D, 4>(
							even_orientation_num/(unsigned long)D2C_EULERS_PER_BLOCK_REF3D,
							D2C_BLOCK_SIZE_REF3D,
							d_eulers,
							trans_x,
							trans_y,
							trans_z,
							Fimg_real,
							Fimg_imag,
							projector,
							corr_img,
							diff2s,
							translation_num,
							image_size,
							stream);
				}

				if (rest != 0)
				{
					if(data_is_3D)
						AccUtilities::diff2_coarse<true,true, D2C_BLOCK_SIZE_DATA3D, 1, 4>(
							rest,
							D2C_BLOCK_SIZE_DATA3D,
							&d_eulers[9*even_orientation_num],
							trans_x,
							trans_y,
							trans_z,
							Fimg_real,
							Fimg_imag,
							projector,
							corr_img,
							&diff2s[translation_num*even_orientation_num],
							translation_num,
							image_size,
							stream);
					else
						AccUtilities::diff2_coarse<true,false, D2C_BLOCK_SIZE_REF3D, 1, 4>(
							rest,
							D2C_BLOCK_SIZE_REF3D,
							&d_eulers[9*even_orientation_num],
							trans_x,
							trans_y,
							trans_z,
							Fimg_real,
							Fimg_imag,
							projector,
							corr_img,
							&diff2s[translation_num*even_orientation_num],
							translation_num,
							image_size,
							stream);
				}
			}
			else if (translation_num <= blocks3D*2)
			{
				if (even_orientation_num != 0)
				{
					if(data_is_3D)
						AccUtilities::diff2_coarse<true,true, D2C_BLOCK_SIZE_DATA3D*2, D2C_EULERS_PER_BLOCK_DATA3D, 4>(
							even_orientation_num/(unsigned long)D2C_EULERS_PER_BLOCK_DATA3D,
							D2C_BLOCK_SIZE_DATA3D*2,
							d_eulers,
							trans_x,
							trans_y,
							trans_z,
							Fimg_real,
							Fimg_imag,
							projector,
							corr_img,
							diff2s,
							translation_num,
							image_size,
							stream);
					else
						AccUtilities::diff2_coarse<true,false, D2C_BLOCK_SIZE_REF3D*2, D2C_EULERS_PER_BLOCK_REF3D, 4>(
							even_orientation_num/(unsigned long)D2C_EULERS_PER_BLOCK_REF3D,
							D2C_BLOCK_SIZE_REF3D*2,
							d_eulers,
							trans_x,
							trans_y,
							trans_z,
							Fimg_real,
							Fimg_imag,
							projector,
							corr_img,
							diff2s,
							translation_num,
							image_size,
							stream);

				}

				if (rest != 0)
				{
					if(data_is_3D)
						AccUtilities::diff2_coarse<true, true, D2C_BLOCK_SIZE_DATA3D*2, 1, 4>(
							rest,
							D2C_BLOCK_SIZE_DATA3D*2,
							&d_eulers[9*even_orientation_num],
							trans_x,
							trans_y,
							trans_z,
							Fimg_real,
							Fimg_imag,
							projector,
							corr_img,
							&diff2s[translation_num*even_orientation_num],
							translation_num,
							image_size,
							stream);
					else
						AccUtilities::diff2_coarse<true,false, D2C_BLOCK_SIZE_REF3D*2, 1, 4>(
							rest,
							D2C_BLOCK_SIZE_REF3D*2,
							&d_eulers[9*even_orientation_num],
							trans_x,
							trans_y,
							trans_z,
							Fimg_real,
							Fimg_imag,
							projector,
							corr_img,
							&diff2s[translation_num*even_orientation_num],
							translation_num,
							image_size,
							stream);
				}
			}
			else if (translation_num <= blocks3D*4)
			{
				if (even_orientation_num != 0)
				{
					if(data_is_3D)
						AccUtilities::diff2_coarse<true,true, D2C_BLOCK_SIZE_DATA3D*4, D2C_EULERS_PER_BLOCK_DATA3D, 4>(
							even_orientation_num/(unsigned long)D2C_EULERS_PER_BLOCK_DATA3D,
							D2C_BLOCK_SIZE_DATA3D*4,
							d_eulers,
							trans_x,
							trans_y,
							trans_z,
							Fimg_real,
							Fimg_imag,
							projector,
							corr_img,
							diff2s,
							translation_num,
							image_size,
							stream);
					else
						AccUtilities::diff2_coarse<true,false, D2C_BLOCK_SIZE_REF3D*4, D2C_EULERS_PER_BLOCK_REF3D, 4>(
							even_orientation_num/(unsigned long)D2C_EULERS_PER_BLOCK_REF3D,
							D2C_BLOCK_SIZE_REF3D*4,
							d_eulers,
							trans_x,
							trans_y,
							trans_z,
							Fimg_real,
							Fimg_imag,
							projector,
							corr_img,
							diff2s,
							translation_num,
							image_size,
							stream);
				}

				if (rest != 0)
				{
					if(data_is_3D)
						AccUtilities::diff2_coarse<true,true, D2C_BLOCK_SIZE_DATA3D*4, 1, 4>(
							rest,
							D2C_BLOCK_SIZE_DATA3D*4,
							&d_eulers[9*even_orientation_num],
							trans_x,
							trans_y,
							trans_z,
							Fimg_real,
							Fimg_imag,
							projector,
							corr_img,
							&diff2s[translation_num*even_orientation_num],
							translation_num,
							image_size,
							stream);
					else
						AccUtilities::diff2_coarse<true,false, D2C_BLOCK_SIZE_REF3D*4, 1, 4>(
							rest,
							D2C_BLOCK_SIZE_REF3D*4,
							&d_eulers[9*even_orientation_num],
							trans_x,
							trans_y,
							trans_z,
							Fimg_real,
							Fimg_imag,
							projector,
							corr_img,
							&diff2s[translation_num*even_orientation_num],
							translation_num,
							image_size,
							stream);
				}
			}
#ifndef ACC_DOUBLE_PRECISION
			else
			{
				if (even_orientation_num != 0)
				{
					if(data_is_3D)
						AccUtilities::diff2_coarse<true,true, D2C_BLOCK_SIZE_DATA3D*8, D2C_EULERS_PER_BLOCK_DATA3D, 4>(
							even_orientation_num/(unsigned long)D2C_EULERS_PER_BLOCK_DATA3D,
							D2C_BLOCK_SIZE_DATA3D*8,
							d_eulers,
							trans_x,
							trans_y,
							trans_z,
							Fimg_real,
							Fimg_imag,
							projector,
							corr_img,
							diff2s,
							translation_num,
							image_size,
							stream);
					else
						AccUtilities::diff2_coarse<true,false, D2C_BLOCK_SIZE_REF3D*8, D2C_EULERS_PER_BLOCK_REF3D, 4>(
							even_orientation_num/(unsigned long)D2C_EULERS_PER_BLOCK_REF3D,
							D2C_BLOCK_SIZE_REF3D*8,
							d_eulers,
							trans_x,
							trans_y,
							trans_z,
							Fimg_real,
							Fimg_imag,
							projector,
							corr_img,
							diff2s,
							translation_num,
							image_size,
							stream);
				}

				if (rest != 0)
				{
					if(data_is_3D)
						AccUtilities::diff2_coarse<true,true, D2C_BLOCK_SIZE_DATA3D*8, 1, 4>(
							rest,
							D2C_BLOCK_SIZE_DATA3D*8,
							&d_eulers[9*even_orientation_num],
							trans_x,
							trans_y,
							trans_z,
							Fimg_real,
							Fimg_imag,
							projector,
							corr_img,
							&diff2s[translation_num*even_orientation_num],
							translation_num,
							image_size,
							stream);
					else
						AccUtilities::diff2_coarse<true,false, D2C_BLOCK_SIZE_REF3D*8, 1, 4>(
							rest,
							D2C_BLOCK_SIZE_REF3D*8,
							&d_eulers[9*even_orientation_num],
							trans_x,
							trans_y,
							trans_z,
							Fimg_real,
							Fimg_imag,
							projector,
							corr_img,
							&diff2s[translation_num*even_orientation_num],
							translation_num,
							image_size,
							stream);
				}
			}
#endif
#endif  // End of non-SYCL code
		}  // projector.mdlZ!=0
		else
		{
#ifdef _SYCL_ENABLED
			assert(translation_num <= D2C_BLOCK_SIZE_2D);

			long unsigned rest = orientation_num % (unsigned long)D2C_EULERS_PER_BLOCK_2D;
			long unsigned even_orientation_num = orientation_num - rest;
			long unsigned grid_size = (D2C_EULERS_PER_BLOCK_2D == 1) ? orientation_num : even_orientation_num/(unsigned long)D2C_EULERS_PER_BLOCK_2D;

			if (even_orientation_num)
			{
				if(data_is_3D)
					AccUtilities::diff2_coarse<false,true, D2C_BLOCK_SIZE_2D, D2C_EULERS_PER_BLOCK_2D, PREFETCH_FRACTION_2D>(
						grid_size,
						D2C_BLOCK_SIZE_2D,
						d_eulers,
						trans_x,
						trans_y,
						trans_z,
						Fimg_real,
						Fimg_imag,
						projector,
						corr_img,
						diff2s,
						translation_num,
						image_size,
						stream);
				else
					AccUtilities::diff2_coarse<false,false, D2C_BLOCK_SIZE_2D, D2C_EULERS_PER_BLOCK_2D, PREFETCH_FRACTION_2D>(
						grid_size,
						D2C_BLOCK_SIZE_2D,
						d_eulers,
						trans_x,
						trans_y,
						trans_z,
						Fimg_real,
						Fimg_imag,
						projector,
						corr_img,
						diff2s,
						translation_num,
						image_size,
						stream);
			}

			if (rest && D2C_EULERS_PER_BLOCK_2D != 1)
			{
				if (data_is_3D)
					AccUtilities::diff2_coarse<false,true, D2C_BLOCK_SIZE_2D, 1, PREFETCH_FRACTION_2D>(
						rest,
						D2C_BLOCK_SIZE_2D,
						&d_eulers[9*even_orientation_num],
						trans_x,
						trans_y,
						trans_z,
						Fimg_real,
						Fimg_imag,
						projector,
						corr_img,
						&diff2s[translation_num*even_orientation_num],
						translation_num,
						image_size,
						stream);
				else
					AccUtilities::diff2_coarse<false,false, D2C_BLOCK_SIZE_2D, 1, PREFETCH_FRACTION_2D>(
						rest,
						D2C_BLOCK_SIZE_2D,
						&d_eulers[9*even_orientation_num],
						trans_x,
						trans_y,
						trans_z,
						Fimg_real,
						Fimg_imag,
						projector,
						corr_img,
						&diff2s[translation_num*even_orientation_num],
						translation_num,
						image_size,
						stream);
			}
#else
			if (translation_num > D2C_BLOCK_SIZE_2D)
			{
				printf("Number of coarse translations larger than %d on the GPU not supported.\n", D2C_BLOCK_SIZE_2D);
				fflush(stdout);
				exit(1);
			}


			long unsigned rest = orientation_num % (unsigned long)D2C_EULERS_PER_BLOCK_2D;
			long unsigned even_orientation_num = orientation_num - rest;

			if (even_orientation_num != 0)
			{
				if(data_is_3D)
					AccUtilities::diff2_coarse<false,true, D2C_BLOCK_SIZE_2D, D2C_EULERS_PER_BLOCK_2D, 2>(
						even_orientation_num/(unsigned long)D2C_EULERS_PER_BLOCK_2D,
						D2C_BLOCK_SIZE_2D,
						d_eulers,
						trans_x,
						trans_y,
						trans_z,
						Fimg_real,
						Fimg_imag,
						projector,
						corr_img,
						diff2s,
						translation_num,
						image_size,
						stream);
				else
					AccUtilities::diff2_coarse<false,false, D2C_BLOCK_SIZE_2D, D2C_EULERS_PER_BLOCK_2D, 2>(
						even_orientation_num/(unsigned long)D2C_EULERS_PER_BLOCK_2D,
						D2C_BLOCK_SIZE_2D,
						d_eulers,
						trans_x,
						trans_y,
						trans_z,
						Fimg_real,
						Fimg_imag,
						projector,
						corr_img,
						diff2s,
						translation_num,
						image_size,
						stream);
				#ifdef _CUDA_ENABLED
				LAUNCH_HANDLE_ERROR(cudaGetLastError());
				#elif _HIP_ENABLED
				LAUNCH_HANDLE_ERROR(hipGetLastError());
				#endif
			}

			if (rest != 0)
			{
				if(data_is_3D)
					AccUtilities::diff2_coarse<false,true, D2C_BLOCK_SIZE_2D, 1, 2>(
						rest,
						D2C_BLOCK_SIZE_2D,
						&d_eulers[9*even_orientation_num],
						trans_x,
						trans_y,
						trans_z,
						Fimg_real,
						Fimg_imag,
						projector,
						corr_img,
						&diff2s[translation_num*even_orientation_num],
						translation_num,
						image_size,
						stream);
				else
					AccUtilities::diff2_coarse<false,false, D2C_BLOCK_SIZE_2D, 1, 2>(
						rest,
						D2C_BLOCK_SIZE_2D,
						&d_eulers[9*even_orientation_num],
						trans_x,
						trans_y,
						trans_z,
						Fimg_real,
						Fimg_imag,
						projector,
						corr_img,
						&diff2s[translation_num*even_orientation_num],
						translation_num,
						image_size,
						stream);
				#ifdef _CUDA_ENABLED
				LAUNCH_HANDLE_ERROR(cudaGetLastError());
				#elif _HIP_ENABLED
				LAUNCH_HANDLE_ERROR(hipGetLastError());
				#endif
			}
#endif  // End of non-SYCL code
		}  // projector.mdlZ==0
	}  // !do_CC
	else
	{  // do_CC
// TODO - find a more compact way to represent these combinations resulting in
// a single call to diff2_CC_course?
		// dim3 CCblocks(orientation_num,translation_num);
		if(data_is_3D)
#if defined ALTCPU || defined _SYCL_ENABLED
			AccUtilities::diff2_CC_coarse<true,true,D2C_CC_BLOCK_SIZE_DATA3D>(
#else
			AccUtilities::diff2_CC_coarse<true,true,D2C_BLOCK_SIZE_DATA3D>(
#endif
				orientation_num,
				D2C_BLOCK_SIZE_DATA3D,
				d_eulers,
				Fimg_real,
				Fimg_imag,
				trans_x,
				trans_y,
				trans_z,
				projector,
				corr_img,
				diff2s,
				translation_num,
				image_size,
				local_sqrtXi2,
				stream);
		else if(projector.mdlZ!=0)
#if defined ALTCPU || defined _SYCL_ENABLED
			AccUtilities::diff2_CC_coarse<true,false,D2C_CC_BLOCK_SIZE_REF3D>(
#else
			AccUtilities::diff2_CC_coarse<true,false,D2C_BLOCK_SIZE_REF3D>(
#endif
				orientation_num,
				D2C_BLOCK_SIZE_REF3D,
				d_eulers,
				Fimg_real,
				Fimg_imag,
				trans_x,
				trans_y,
				trans_z,
				projector,
				corr_img,
				diff2s,
				translation_num,
				image_size,
				local_sqrtXi2,
				stream);
		else
#if defined ALTCPU || defined _SYCL_ENABLED
			AccUtilities::diff2_CC_coarse<false,false,D2C_CC_BLOCK_SIZE_2D>(
#else
			AccUtilities::diff2_CC_coarse<false,false,D2C_BLOCK_SIZE_2D>(
#endif
				orientation_num,
				D2C_BLOCK_SIZE_2D,
				d_eulers,
				Fimg_real,
				Fimg_imag,
				trans_x,
				trans_y,
				trans_z,
				projector,
				corr_img,
				diff2s,
				translation_num,
				image_size,
				local_sqrtXi2,
				stream);
		#ifdef _CUDA_ENABLED
		LAUNCH_HANDLE_ERROR(cudaGetLastError());
		#elif _HIP_ENABLED
		LAUNCH_HANDLE_ERROR(hipGetLastError());
		#endif
	} // do_CC
}


#ifdef _CUDA_ENABLED
template<bool elidePassBarriers>
static inline void launchFinePre(long unsigned jobs, cudaStream_t stream, int fd3_chunk,
		XFLOAT *eulers, const XFLOAT *shifted, const AccProjectorKernel &projector,
		XFLOAT *corr, XFLOAT *scores, unsigned pixels, XFLOAT seed, long unsigned *rot,
		long unsigned *translations, long unsigned *jobOrigin, long unsigned *jobCount)
{
	constexpr int block = D2F_BLOCK_SIZE_REF3D;
	if (fd3_chunk > 16)
		cuda_kernel_diff2_fine_pre_g<block,32,elidePassBarriers><<<jobs,block,0,stream>>>(
			eulers, shifted, projector, corr, scores, pixels, seed, rot, translations, jobOrigin, jobCount);
	else if (fd3_chunk > 0)
		cuda_kernel_diff2_fine_pre_g<block,16,elidePassBarriers><<<jobs,block,0,stream>>>(
			eulers, shifted, projector, corr, scores, pixels, seed, rot, translations, jobOrigin, jobCount);
	else
		cuda_kernel_diff2_fine_pre<block,D2F_CHUNK_REF3D,elidePassBarriers><<<jobs,block,0,stream>>>(
			eulers, shifted, projector, corr, scores, pixels, seed, rot, translations, jobOrigin, jobCount);
}
#endif

void runDiff2KernelFine(
		AccProjectorKernel &projector,
		XFLOAT *corr_img,
		XFLOAT *Fimgs_real,
		XFLOAT *Fimgs_imag,
		XFLOAT *trans_x,
		XFLOAT *trans_y,
		XFLOAT *trans_z,
		XFLOAT *eulers,
		long unsigned *rot_id,
		long unsigned *rot_idx,
		long unsigned *trans_idx,
		long unsigned *job_idx,
		long unsigned *job_num,
		XFLOAT *diff2s,
		OptimisationParamters &op,
		MlOptimiser *baseMLO,
		long unsigned orientation_num,
		long unsigned translation_num,
		long unsigned significant_num,
		unsigned long image_size,
		int img_id,
		int exp_iclass,
		deviceStream_t stream,
		long unsigned job_num_count,
		bool do_CC,
		bool data_is_3D,
		XFLOAT *shifted,
		int fd3_chunk)
{
    long unsigned block_dim = job_num_count;

    if(!do_CC)
    {
// TODO - find a more compact way to represent these combinations resulting in
// a single call to diff2_fine?
			if(data_is_3D)
				AccUtilities::diff2_fine<true,true, D2F_BLOCK_SIZE_DATA3D, D2F_CHUNK_DATA3D>(
					block_dim,
					D2F_BLOCK_SIZE_DATA3D,
					eulers,
					Fimgs_real,
					Fimgs_imag,
					trans_x,
					trans_y,
					trans_z,
					projector,
					corr_img,    // in these non-CC kernels this is effectively an adjusted MinvSigma2
					diff2s,
					image_size,
					op.highres_Xi2_img[img_id] / 2.,
					orientation_num,
					translation_num,
					job_num_count, //significant_num,
					rot_idx,
					trans_idx,
					job_idx,
					job_num,
					stream);
#ifdef _CUDA_ENABLED
			else if (projector.mdlZ != 0 && shifted != nullptr)
			{
				static const bool elide = [] {
					const char *flag = std::getenv("RELION_H7_FINE_ELIDE_BARRIERS");
					return flag == nullptr || flag[0] == '\0' || flag[0] == '1';
				}();
				const XFLOAT seed = (XFLOAT)(op.highres_Xi2_img[img_id] / 2.);
				if (elide)
					launchFinePre<true>(block_dim, stream, fd3_chunk, eulers, shifted, projector, corr_img,
						diff2s, (unsigned)image_size, seed, rot_idx, trans_idx, job_idx, job_num);
				else
					launchFinePre<false>(block_dim, stream, fd3_chunk, eulers, shifted, projector, corr_img,
						diff2s, (unsigned)image_size, seed, rot_idx, trans_idx, job_idx, job_num);
			}
#endif
			else if(projector.mdlZ!=0)
				AccUtilities::diff2_fine<true,false,D2F_BLOCK_SIZE_REF3D,D2F_CHUNK_REF3D>(
					block_dim,
					D2F_BLOCK_SIZE_REF3D,
					eulers,
					Fimgs_real,
					Fimgs_imag,
					trans_x,
					trans_y,
					trans_z,
					projector,
					corr_img,    // in these non-CC kernels this is effectively an adjusted MinvSigma2
					diff2s,
					image_size,
					op.highres_Xi2_img[img_id] / 2.,
					orientation_num,
					translation_num,
					job_num_count, //significant_num,
					rot_idx,
					trans_idx,
					job_idx,
					job_num,
					stream);
			else
				AccUtilities::diff2_fine<false,false,D2F_BLOCK_SIZE_2D,D2F_CHUNK_2D>(
					block_dim,
					D2F_BLOCK_SIZE_2D,
					eulers,
					Fimgs_real,
					Fimgs_imag,
					trans_x,
					trans_y,
					trans_z,
					projector,
					corr_img,    // in these non-CC kernels this is effectively an adjusted MinvSigma2
					diff2s,
					image_size,
					op.highres_Xi2_img[img_id] / 2.,
					orientation_num,
					translation_num,
					job_num_count, //significant_num,
					rot_idx,
					trans_idx,
					job_idx,
					job_num,
					stream);
		#ifdef _CUDA_ENABLED
		LAUNCH_HANDLE_ERROR(cudaGetLastError());
		#elif _HIP_ENABLED
		LAUNCH_HANDLE_ERROR(hipGetLastError());
		#endif
    }
    else
    {
// TODO - find a more compact way to represent these combinations resulting in
// a single call to diff2_CC_fine?
    	if(data_is_3D)
			AccUtilities::diff2_CC_fine<true,true,D2F_BLOCK_SIZE_DATA3D,D2F_CHUNK_DATA3D>(
				block_dim,
				D2F_BLOCK_SIZE_DATA3D,
				eulers,
				Fimgs_real,
				Fimgs_imag,
				trans_x,
				trans_y,
				trans_z,
				projector,
				corr_img,
				diff2s,
				image_size,
				op.highres_Xi2_img[img_id] / 2.,
				(XFLOAT) op.local_sqrtXi2[img_id],
				orientation_num,
				translation_num,
				job_num_count, //significant_num,
				rot_idx,
				trans_idx,
				job_idx,
				job_num,
				stream);
    	else if(projector.mdlZ!=0)
			AccUtilities::diff2_CC_fine<true,false,D2F_BLOCK_SIZE_REF3D,D2F_CHUNK_REF3D>(
				block_dim,
				D2F_BLOCK_SIZE_REF3D,
				eulers,
				Fimgs_real,
				Fimgs_imag,
				trans_x,
				trans_y,
				trans_z,
				projector,
				corr_img,
				diff2s,
				image_size,
				op.highres_Xi2_img[img_id] / 2.,
				(XFLOAT) op.local_sqrtXi2[img_id],
				orientation_num,
				translation_num,
				job_num_count, //significant_num,
				rot_idx,
				trans_idx,
				job_idx,
				job_num,
				stream);
		else
			AccUtilities::diff2_CC_fine<false,false,D2F_BLOCK_SIZE_2D,D2F_CHUNK_2D>(
				block_dim,
				D2F_BLOCK_SIZE_2D,
				eulers,
				Fimgs_real,
				Fimgs_imag,
				trans_x,
				trans_y,
				trans_z,
				projector,
				corr_img,
				diff2s,
				image_size,
				op.highres_Xi2_img[img_id] / 2.,
				(XFLOAT) op.local_sqrtXi2[img_id],
				orientation_num,
				translation_num,
				job_num_count, //significant_num,
				rot_idx,
				trans_idx,
				job_idx,
				job_num,
				stream);
		#ifdef _CUDA_ENABLED
		LAUNCH_HANDLE_ERROR(cudaGetLastError());
		#elif _HIP_ENABLED
		LAUNCH_HANDLE_ERROR(hipGetLastError());
		#endif
    }

}

void runCollect2jobs(	int grid_dim,
						XFLOAT * oo_otrans_x,          // otrans-size -> make const
						XFLOAT * oo_otrans_y,          // otrans-size -> make const
						XFLOAT * oo_otrans_z,          // otrans-size -> make const
						XFLOAT * myp_oo_otrans_x2y2z2, // otrans-size -> make const
						XFLOAT * weights,
						XFLOAT significant_weight,
						XFLOAT sum_weight,
						unsigned long nr_trans,
						unsigned long nr_oversampled_trans,
						unsigned long nr_oversampled_rot,
						unsigned long oversamples,
						bool skip_rots,
						XFLOAT * p_weights,
						XFLOAT * p_thr_wsum_prior_offsetx_class,
						XFLOAT * p_thr_wsum_prior_offsety_class,
						XFLOAT * p_thr_wsum_prior_offsetz_class,
						XFLOAT * p_thr_wsum_sigma2_offset,
						size_t * rot_idx,
						size_t * trans_idx,
						size_t * jobOrigin,
						size_t * jobExtent,
						bool data_is_3D,
						deviceStream_t stream)
{
	if (data_is_3D) {
#ifdef _CUDA_ENABLED
	dim3 numblocks(grid_dim);
	size_t shared_buffer = sizeof(XFLOAT)*SUMW_BLOCK_SIZE*5; // x+y+z+myp+weights
	cuda_kernel_collect2jobs<true><<<numblocks,SUMW_BLOCK_SIZE,shared_buffer>>>(
			oo_otrans_x,          // otrans-size -> make const
			oo_otrans_y,          // otrans-size -> make const
			oo_otrans_z,          // otrans-size -> make const
			myp_oo_otrans_x2y2z2, // otrans-size -> make const
			weights,
			significant_weight,
			sum_weight,
			nr_trans,
			nr_oversampled_trans,
			nr_oversampled_rot,
			oversamples,
			skip_rots,
			p_weights,
			p_thr_wsum_prior_offsetx_class,
			p_thr_wsum_prior_offsety_class,
			p_thr_wsum_prior_offsetz_class,
			p_thr_wsum_sigma2_offset,
			rot_idx,
			trans_idx,
			jobOrigin,
			jobExtent);
#elif _HIP_ENABLED
	dim3 numblocks(grid_dim);
	size_t shared_buffer = sizeof(XFLOAT)*SUMW_BLOCK_SIZE*5; // x+y+z+myp+weights
	hipLaunchKernelGGL(HIP_KERNEL_NAME(hip_kernel_collect2jobs<true>), numblocks, dim3(SUMW_BLOCK_SIZE), shared_buffer, stream,
			oo_otrans_x,          // otrans-size -> make const
			oo_otrans_y,          // otrans-size -> make const
			oo_otrans_z,          // otrans-size -> make const
			myp_oo_otrans_x2y2z2, // otrans-size -> make const
			weights,
			significant_weight,
			sum_weight,
			nr_trans,
			nr_oversampled_trans,
			nr_oversampled_rot,
			oversamples,
			skip_rots,
			p_weights,
			p_thr_wsum_prior_offsetx_class,
			p_thr_wsum_prior_offsety_class,
			p_thr_wsum_prior_offsetz_class,
			p_thr_wsum_sigma2_offset,
			rot_idx,
			trans_idx,
			jobOrigin,
			jobExtent);
#elif _SYCL_ENABLED
	syclKernels::collect2jobs<true>(grid_dim, SUMW_BLOCK_SIZE,
				oo_otrans_x,          // otrans-size -> make const
				oo_otrans_y,          // otrans-size -> make const
				oo_otrans_z,          // otrans-size -> make const
				myp_oo_otrans_x2y2z2, // otrans-size -> make const
				weights,
				significant_weight,
				sum_weight,
				nr_trans,
				nr_oversampled_trans,
				nr_oversampled_rot,
				oversamples,
				skip_rots,
				p_weights,
				p_thr_wsum_prior_offsetx_class,
				p_thr_wsum_prior_offsety_class,
				p_thr_wsum_prior_offsetz_class,
				p_thr_wsum_sigma2_offset,
				rot_idx,
				trans_idx,
				jobOrigin,
				jobExtent);
#else
		CpuKernels::collect2jobs<true>(grid_dim, SUMW_BLOCK_SIZE,
				oo_otrans_x,          // otrans-size -> make const
				oo_otrans_y,          // otrans-size -> make const
				oo_otrans_z,          // otrans-size -> make const
				myp_oo_otrans_x2y2z2, // otrans-size -> make const
				weights,
				significant_weight,
				sum_weight,
				nr_trans,
				nr_oversampled_trans,
				nr_oversampled_rot,
				oversamples,
				skip_rots,
				p_weights,
				p_thr_wsum_prior_offsetx_class,
				p_thr_wsum_prior_offsety_class,
				p_thr_wsum_prior_offsetz_class,
				p_thr_wsum_sigma2_offset,
				rot_idx,
				trans_idx,
				jobOrigin,
				jobExtent);
#endif
	}
	else
	{
#ifdef _CUDA_ENABLED
	dim3 numblocks(grid_dim);
	size_t shared_buffer = sizeof(XFLOAT)*SUMW_BLOCK_SIZE*4; // x+y+myp+weights
	cuda_kernel_collect2jobs<false><<<numblocks,SUMW_BLOCK_SIZE,shared_buffer>>>(
			oo_otrans_x,          // otrans-size -> make const
			oo_otrans_y,          // otrans-size -> make const
			oo_otrans_z,          // otrans-size -> make const
			myp_oo_otrans_x2y2z2, // otrans-size -> make const
			weights,
			significant_weight,
			sum_weight,
			nr_trans,
			nr_oversampled_trans,
			nr_oversampled_rot,
			oversamples,
			skip_rots,
			p_weights,
			p_thr_wsum_prior_offsetx_class,
			p_thr_wsum_prior_offsety_class,
			p_thr_wsum_prior_offsetz_class,
			p_thr_wsum_sigma2_offset,
			rot_idx,
			trans_idx,
			jobOrigin,
			jobExtent);
#elif _HIP_ENABLED
	dim3 numblocks(grid_dim);
	size_t shared_buffer = sizeof(XFLOAT)*SUMW_BLOCK_SIZE*4; // x+y+myp+weights
	hipLaunchKernelGGL(HIP_KERNEL_NAME(hip_kernel_collect2jobs<false>), numblocks, dim3(SUMW_BLOCK_SIZE), shared_buffer, stream,
			oo_otrans_x,          // otrans-size -> make const
			oo_otrans_y,          // otrans-size -> make const
			oo_otrans_z,          // otrans-size -> make const
			myp_oo_otrans_x2y2z2, // otrans-size -> make const
			weights,
			significant_weight,
			sum_weight,
			nr_trans,
			nr_oversampled_trans,
			nr_oversampled_rot,
			oversamples,
			skip_rots,
			p_weights,
			p_thr_wsum_prior_offsetx_class,
			p_thr_wsum_prior_offsety_class,
			p_thr_wsum_prior_offsetz_class,
			p_thr_wsum_sigma2_offset,
			rot_idx,
			trans_idx,
			jobOrigin,
			jobExtent);
#elif _SYCL_ENABLED
	syclKernels::collect2jobs<false>(grid_dim, SUMW_BLOCK_SIZE,
			oo_otrans_x,          // otrans-size -> make const
			oo_otrans_y,          // otrans-size -> make const
			oo_otrans_z,          // otrans-size -> make const
			myp_oo_otrans_x2y2z2, // otrans-size -> make const
			weights,
			significant_weight,
			sum_weight,
			nr_trans,
			nr_oversampled_trans,
			nr_oversampled_rot,
			oversamples,
			skip_rots,
			p_weights,
			p_thr_wsum_prior_offsetx_class,
			p_thr_wsum_prior_offsety_class,
			p_thr_wsum_prior_offsetz_class,
			p_thr_wsum_sigma2_offset,
			rot_idx,
			trans_idx,
			jobOrigin,
			jobExtent);
#else
	CpuKernels::collect2jobs<false>(grid_dim, SUMW_BLOCK_SIZE,
			oo_otrans_x,          // otrans-size -> make const
			oo_otrans_y,          // otrans-size -> make const
			oo_otrans_z,          // otrans-size -> make const
			myp_oo_otrans_x2y2z2, // otrans-size -> make const
			weights,
			significant_weight,
			sum_weight,
			nr_trans,
			nr_oversampled_trans,
			nr_oversampled_rot,
			oversamples,
			skip_rots,
			p_weights,
			p_thr_wsum_prior_offsetx_class,
			p_thr_wsum_prior_offsety_class,
			p_thr_wsum_prior_offsetz_class,
			p_thr_wsum_sigma2_offset,
			rot_idx,
			trans_idx,
			jobOrigin,
			jobExtent);
#endif
	}
}

#define WINDOW_FT_BLOCK_SIZE 128

void windowFourierTransform2(
		AccPtr<ACCCOMPLEX > &d_in,
		AccPtr<ACCCOMPLEX > &d_out,
		size_t iX, size_t iY, size_t iZ, //Input dimensions
		size_t oX, size_t oY, size_t oZ,  //Output dimensions
		size_t Npsi,
		size_t pos,
		deviceStream_t stream)
{
	if (iX > 1 && iY/2 + 1 != iX)
		REPORT_ERROR("windowFourierTransform ERROR: the Fourier transform should be of an image with equal sizes in all dimensions!");

//	if (oX == iX)
//		REPORT_ERROR("windowFourierTransform ERROR: there is a one-to-one map between input and output!");


	deviceInitComplexValue<ACCCOMPLEX>(d_out, (XFLOAT)0.);
	#ifdef _HIP_ENABLED
	HANDLE_ERROR(hipStreamSynchronize(d_out.getStream()));
	#endif
	if(oX==iX)
	{
	#ifdef _CUDA_ENABLED
		cudaCpyDeviceToDevice(&d_in(pos), ~d_out, oX*oY*oZ*Npsi, d_out.getStream() );
	#elif _HIP_ENABLED
		HANDLE_ERROR(hipStreamSynchronize(d_in.getStream()));
		hipCpyDeviceToDevice(&d_in(pos), ~d_out, oX*oY*oZ*Npsi, d_out.getStream() );
	#else
		memcpy(&d_out[0], &d_in[0], oX*oY*oZ*Npsi*sizeof(ACCCOMPLEX));
	#endif
		return;
	}

	if (oX > iX)
	{
		long int max_r2 = (iX - 1) * (iX - 1);

#ifdef _CUDA_ENABLED
		dim3 grid_dim(ceil((float)(iX*iY*iZ) / (float) WINDOW_FT_BLOCK_SIZE),Npsi);
		cuda_kernel_window_fourier_transform<true><<< grid_dim, WINDOW_FT_BLOCK_SIZE, 0, d_out.getStream() >>>(
				&d_in(pos),
				~d_out,
				iX, iY, iZ, iX * iY, //Input dimensions
				oX, oY, oZ, oX * oY, //Output dimensions
				iX*iY*iZ,
				WINDOW_FT_BLOCK_SIZE,
				max_r2);
		LAUNCH_HANDLE_ERROR(cudaGetLastError());
#elif _HIP_ENABLED
		dim3 grid_dim(ceil((float)(iX*iY*iZ) / (float) WINDOW_FT_BLOCK_SIZE),Npsi);
		hipLaunchKernelGGL(HIP_KERNEL_NAME(hip_kernel_window_fourier_transform<true>), grid_dim, dim3(WINDOW_FT_BLOCK_SIZE), 0, d_out.getStream(),
				&d_in(pos),
				~d_out,
				iX, iY, iZ, iX * iY, //Input dimensions
				oX, oY, oZ, oX * oY, //Output dimensions
				iX*iY*iZ,
				WINDOW_FT_BLOCK_SIZE,
				max_r2);
		LAUNCH_HANDLE_ERROR(hipGetLastError());
#elif _SYCL_ENABLED
		size_t grid_dim = (size_t)( ceil((float)(iX*iY*iZ) / (float) WINDOW_FT_BLOCK_SIZE));
		syclKernels::window_fourier_transform<true>(
				grid_dim,
				Npsi,
				WINDOW_FT_BLOCK_SIZE,
				&d_in[pos],
				&d_out[0],
				iX, iY, iZ, iX * iY, //Input dimensions
				oX, oY, oZ, oX * oY, //Output dimensions
				iX*iY*iZ,
				max_r2);
#else
		size_t grid_dim = (size_t)( ceil((float)(iX*iY*iZ) / (float) WINDOW_FT_BLOCK_SIZE));
		CpuKernels::window_fourier_transform<true>(
				grid_dim,
				Npsi,
				WINDOW_FT_BLOCK_SIZE,
				&d_in[pos],
				&d_out[0],
				iX, iY, iZ, iX * iY, //Input dimensions
				oX, oY, oZ, oX * oY, //Output dimensions
				iX*iY*iZ,
				max_r2);
#endif
	}
	else
	{
#ifdef _CUDA_ENABLED
		dim3 grid_dim(ceil((float)(oX*oY*oZ) / (float) WINDOW_FT_BLOCK_SIZE),Npsi);
		cuda_kernel_window_fourier_transform<false><<< grid_dim, WINDOW_FT_BLOCK_SIZE, 0, d_out.getStream() >>>(
				&d_in(pos),
				~d_out,
				iX, iY, iZ, iX * iY, //Input dimensions
				oX, oY, oZ, oX * oY, //Output dimensions
				oX*oY*oZ,
				WINDOW_FT_BLOCK_SIZE);
		LAUNCH_HANDLE_ERROR(cudaGetLastError());
#elif _HIP_ENABLED
		dim3 grid_dim(ceil((float)(oX*oY*oZ) / (float) WINDOW_FT_BLOCK_SIZE),Npsi);
		hipLaunchKernelGGL(HIP_KERNEL_NAME(hip_kernel_window_fourier_transform<false>), grid_dim, dim3(WINDOW_FT_BLOCK_SIZE), 0, d_out.getStream(),
				&d_in(pos),
				~d_out,
				iX, iY, iZ, iX * iY, //Input dimensions
				oX, oY, oZ, oX * oY, //Output dimensions
				oX*oY*oZ,
				WINDOW_FT_BLOCK_SIZE);
		LAUNCH_HANDLE_ERROR(hipGetLastError());
#elif _SYCL_ENABLED
		int grid_dim = (int)( ceil((float)(oX*oY*oZ) / (float) WINDOW_FT_BLOCK_SIZE));
		syclKernels::window_fourier_transform<false>(
				grid_dim,
				Npsi,
				WINDOW_FT_BLOCK_SIZE,
				&d_in[pos],
				&d_out[0],
				iX, iY, iZ, iX * iY, //Input dimensions
				oX, oY, oZ, oX * oY, //Output dimensions
				oX*oY*oZ
				);
#else
		int grid_dim = (int)( ceil((float)(oX*oY*oZ) / (float) WINDOW_FT_BLOCK_SIZE));
		CpuKernels::window_fourier_transform<false>(
				grid_dim,
				Npsi,
				WINDOW_FT_BLOCK_SIZE,
				&d_in[pos],
				&d_out[0],
				iX, iY, iZ, iX * iY, //Input dimensions
				oX, oY, oZ, oX * oY, //Output dimensions
				oX*oY*oZ
				);
#endif
	}
}

#ifdef _CUDA_ENABLED
// I93-S5: cuda_kernel_calcPowerSpectrum without the power-spectrum and counter atomics, for callers that discard the
// spectrum (MlModel::setFourierTransformMaps outside tau2 updates). Every ddata element is written by the same
// statements in the same order (multiplications only, no contraction possible), so the data array is bitwise identical.
template<typename T>
__global__ void i93_kernel_fauxData(T *dFaux, int padoridim, T *ddata, int data_sz, int max_r2, int min_r2, RFLOAT normfft,
		RFLOAT padding_factor, RFLOAT weight, RFLOAT *dfourier_mask, int fx, int fy, int fz, bool do_fourier_mask)
{
	int idx = blockIdx.x*blockDim.x + threadIdx.x;
	int idy = blockIdx.y*blockDim.y + threadIdx.y;
	int idz = blockIdx.z*blockDim.z + threadIdx.z;
	int XSIZE = padoridim/2+1;
	int dx, dxy;
	dx = (data_sz/2+1);
	dxy = (blockDim.z != 1)? data_sz*dx:0;
	if(idx<XSIZE && idy<padoridim && idz<padoridim)
	{
		int jp = idx;
		int ip = (idy<XSIZE)? idy:idy-padoridim;
		int kp = (idz<XSIZE)? idz:idz-padoridim;
		int r2 = kp*kp + ip*ip + jp*jp;
		if (r2 <= max_r2)
		{
			if (do_fourier_mask)
			{
				int lkp = ROUND(kp/padding_factor);
				int lip = ROUND(ip/padding_factor);
				int ljp = ROUND(jp/padding_factor);
				lkp = (lkp < 0) ? (lkp + fz) : (lkp);
				lip = (lip < 0) ? (lip + fy) : (lip);
				weight = dfourier_mask[lkp*fy*fx + lip*fx + ljp];
			}
			T val;
			val = dFaux[idz*XSIZE*padoridim + idy*XSIZE + idx];
			val.x *= normfft; val.y *= normfft;
			val.x *= weight;  val.y *= weight;
			ddata[(kp+data_sz/2)*dxy + (ip+data_sz/2)*dx+ (jp)] = val;
			val.x = val.y = 0.;
			if (r2 <= min_r2)
				ddata[(kp+data_sz/2)*dxy + (ip+data_sz/2)*dx + (jp)] = val;
		}
	}
}
#endif

void run_calcPowerSpectrum(Complex *dFaux, int padoridim, Complex *ddata, int data_sz, RFLOAT *dpower_spectrum, RFLOAT *dcounter,
											  int max_r2, int min_r2, RFLOAT normfft, RFLOAT padding_factor, RFLOAT weight,
											  RFLOAT *dfourier_mask, int fx, int fy, int fz, bool do_fourier_mask, bool if3D,
											  bool do_ps)
{
#ifdef _CUDA_ENABLED
	dim3 bs(32,4);
	dim3 gs(ceil((padoridim/2+1)/(float)bs.x), ceil(padoridim/(float)bs.y));
	if(if3D)
	{
		bs.z = 2;
		gs.z = ceil(padoridim/(float)bs.z);
	}
	if(!do_ps)
	{
		if(sizeof(RFLOAT) == sizeof(double))
			i93_kernel_fauxData<<<gs,bs>>>((double2*)dFaux,padoridim,(double2*)ddata,data_sz,max_r2,min_r2,normfft,padding_factor,
					weight,dfourier_mask,fx,fy,fz,do_fourier_mask);
		else
			i93_kernel_fauxData<<<gs,bs>>>((float2*)dFaux,padoridim,(float2*)ddata,data_sz,max_r2,min_r2,normfft,padding_factor,
					weight,dfourier_mask,fx,fy,fz,do_fourier_mask);
		LAUNCH_HANDLE_ERROR(cudaGetLastError());
		return;
	}
	if(sizeof(RFLOAT) == sizeof(double))
		cuda_kernel_calcPowerSpectrum<<<gs,bs>>>((double2*)dFaux,padoridim,(double2*)ddata,data_sz,dpower_spectrum,dcounter,
												  max_r2,min_r2,normfft,padding_factor,weight,dfourier_mask,fx,fy,fz,do_fourier_mask);
	else
		cuda_kernel_calcPowerSpectrum<<<gs,bs>>>((float2*)dFaux,padoridim,(float2*)ddata,data_sz,dpower_spectrum,dcounter,
												  max_r2,min_r2,normfft,padding_factor,weight,dfourier_mask,fx,fy,fz,do_fourier_mask);
	LAUNCH_HANDLE_ERROR(cudaGetLastError());
#elif _HIP_ENABLED
	dim3 bs(32,4);
	dim3 gs(ceil((padoridim/2+1)/(float)bs.x), ceil(padoridim/(float)bs.y));
	if(if3D)
	{
		bs.z = 2;
		gs.z = ceil(padoridim/(float)bs.z);
	}
	if(sizeof(RFLOAT) == sizeof(double))
		hipLaunchKernelGGL(HIP_KERNEL_NAME(hip_kernel_calcPowerSpectrum), gs, bs, 0, 0, (double2*)dFaux,padoridim,(double2*)ddata,data_sz,dpower_spectrum,dcounter,
												  max_r2,min_r2,normfft,padding_factor,weight,dfourier_mask,fx,fy,fz,do_fourier_mask);
	else
		hipLaunchKernelGGL(HIP_KERNEL_NAME(hip_kernel_calcPowerSpectrum), gs, bs, 0, 0, (float2*)dFaux,padoridim,(float2*)ddata,data_sz,dpower_spectrum,dcounter,
												  max_r2,min_r2,normfft,padding_factor,weight,dfourier_mask,fx,fy,fz,do_fourier_mask);
	LAUNCH_HANDLE_ERROR(hipGetLastError());
#endif
}

void run_updatePowerSpectrum(RFLOAT *dcounter, int sz, RFLOAT *dpower_spectrum)
{
#ifdef _CUDA_ENABLED
	cuda_kernel_updatePowerSpectrum<<<ceil(sz/(float)256),256>>>(dcounter, dpower_spectrum, sz);
	LAUNCH_HANDLE_ERROR(cudaGetLastError());
#elif _HIP_ENABLED
	hipLaunchKernelGGL(HIP_KERNEL_NAME(hip_kernel_updatePowerSpectrum), dim3(ceil(sz/(float)256)), dim3(256), 0, 0, dcounter, dpower_spectrum, sz);
	LAUNCH_HANDLE_ERROR(hipGetLastError());
#endif
}

void scale(RFLOAT *img, size_t sz, RFLOAT val, deviceStream_t stream)
{
	int block_size = 256;
	int MultiBsize = ceil(sz/(float)block_size);
#if defined _CUDA_ENABLED || defined _HIP_ENABLED
	AccUtilities::multiply(MultiBsize,block_size, stream, img, val, (size_t)sz);
#endif
}

void selfApplyBeamTilt2(MultidimArray<Complex > &Fimg, RFLOAT beamtilt_x, RFLOAT beamtilt_y,
		RFLOAT wavelength, RFLOAT Cs, RFLOAT angpix, int ori_size)
{
	if (Fimg.getDim() != 2)
		REPORT_ERROR("applyBeamTilt can only be done on 2D Fourier Transforms!");

	RFLOAT boxsize = angpix * ori_size;
	RFLOAT factor = 0.360 * Cs * 10000000 * wavelength * wavelength / (boxsize * boxsize * boxsize);

	for (unsigned n = 0 ; n < Fimg.yxdim; n ++)
	{
		unsigned i = n / Fimg.xdim;
		unsigned j = n % Fimg.xdim;
		unsigned jp = j;
		int ip = i < Fimg.xdim ? i : i - Fimg.ydim;

		RFLOAT delta_phase = factor * (ip * ip + jp * jp) * (ip * beamtilt_y + jp * beamtilt_x);
		RFLOAT realval = Fimg.data[i*Fimg.xdim+j].real;
		RFLOAT imagval = Fimg.data[i*Fimg.xdim+j].imag;
		RFLOAT mag = sqrt(realval * realval + imagval * imagval);
		RFLOAT phas = atan2(imagval, realval) + DEG2RAD(delta_phase); // apply phase shift!
		realval = mag * cos(phas);
		imagval = mag * sin(phas);
		Fimg.data[i*Fimg.xdim+j] = Complex(realval, imagval);

	}

}
