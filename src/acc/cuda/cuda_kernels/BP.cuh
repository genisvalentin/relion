#ifndef CUDA_BP_KERNELS_CUH_
#define CUDA_BP_KERNELS_CUH_

#include <cuda_runtime.h>
#include <vector>
#include <iostream>
#include <fstream>
#include "src/acc/acc_projector.h"
#include "src/acc/acc_backprojector.h"
#include "src/acc/cuda/cuda_settings.h"
#include "src/acc/cuda/cuda_kernels/cuda_device_utils.cuh"
#include "src/acc/acc_kernel_impl_select.h"


/*
 *   	BP KERNELS
 */

template < bool CTF_PREMULTIPLIED >
__global__ void cuda_kernel_backproject2D(
		XFLOAT *g_img_real,
		XFLOAT *g_img_imag,
		XFLOAT *g_trans_x,
		XFLOAT *g_trans_y,
		XFLOAT* g_weights,
		XFLOAT* g_Minvsigma2s,
		XFLOAT* g_ctfs,
		unsigned long translation_num,
		XFLOAT significant_weight,
		XFLOAT weight_norm,
		XFLOAT *g_eulers,
		XFLOAT *g_model_real,
		XFLOAT *g_model_imag,
		XFLOAT *g_model_weight,
		int max_r,
		int max_r2,
		XFLOAT padding_factor,
		unsigned img_x,
		unsigned img_y,
		unsigned img_xy,
		unsigned mdl_x,
		int mdl_inity)
{
	unsigned tid = threadIdx.x;
	unsigned img = blockIdx.x;

	int img_y_half = img_y / 2;
	int max_r2_out = max_r2 * padding_factor * padding_factor;

	__shared__ XFLOAT s_eulers[4];

	XFLOAT minvsigma2, ctf, img_real, img_imag, Fweight, real, imag, weight;

	if (tid == 0)
		s_eulers[0] = g_eulers[img*9+0] * padding_factor;
	else if (tid == 1)
		s_eulers[1] = g_eulers[img*9+1] * padding_factor;
	else if (tid == 2)
		s_eulers[2] = g_eulers[img*9+3] * padding_factor;
	else if (tid == 3)
		s_eulers[3] = g_eulers[img*9+4] * padding_factor;

	__syncthreads();

	int pixel_pass_num(ceilf((float)img_xy/(float)BP_2D_BLOCK_SIZE));

	for (unsigned pass = 0; pass < pixel_pass_num; pass++)
	{
		unsigned pixel = (pass * BP_2D_BLOCK_SIZE) + tid;

		if (pixel >= img_xy)
			continue;

		int x = pixel % img_x;
		int y = (int)floorf( (float)pixel / (float)img_x);

		if (y > img_y_half)
		{
			y -= img_y;
		}

		//WAVG
		minvsigma2 = __ldg(&g_Minvsigma2s[pixel]);
		ctf = __ldg(&g_ctfs[pixel]);
		img_real = __ldg(&g_img_real[pixel]);
		img_imag = __ldg(&g_img_imag[pixel]);
		Fweight = (XFLOAT) 0.0;
		real = (XFLOAT) 0.0;
		imag = (XFLOAT) 0.0;

		XFLOAT temp_real, temp_imag;

		for (unsigned long itrans = 0; itrans < translation_num; itrans++)
		{
			weight = g_weights[img * translation_num + itrans];

			if (weight >= significant_weight)
			{
				if(CTF_PREMULTIPLIED)
				{
					weight = (weight / weight_norm) * minvsigma2;
					Fweight += weight * ctf; // SHWS 13feb2020: from now on when ctf_premultiplied, the ctf array actually contains ctf^2!
				}
				else
				{
					weight = (weight / weight_norm) * ctf * minvsigma2;
					Fweight += weight * ctf;
				}

				translatePixel(x, y, g_trans_x[itrans], g_trans_y[itrans], img_real, img_imag, temp_real, temp_imag);

				real += temp_real * weight;
				imag += temp_imag * weight;

			}
		}

		if (Fweight > (XFLOAT) 0.0)
		{

			// Get logical coordinates in the 3D map
			XFLOAT xp = (s_eulers[0] * x + s_eulers[1] * y );
			XFLOAT yp = (s_eulers[2] * x + s_eulers[3] * y );

			// Only consider pixels that are projected inside the allowed circle in output coordinates.
			//     --JZ, Nov. 26th 2018
			if ( ( xp * xp + yp * yp ) > max_r2_out )
				continue;

			// Only asymmetric half is stored
			if (xp < 0)
			{
				// Get complex conjugated hermitian symmetry pair
				xp = -xp;
				yp = -yp;
				imag = -imag;
			}

			int x0 = floorf(xp);
			XFLOAT fx = xp - x0;
			int x1 = x0 + 1;

			int y0 = floorf(yp);
			XFLOAT fy = yp - y0;
			y0 -= mdl_inity;
			int y1 = y0 + 1;

			XFLOAT mfx = (XFLOAT) 1.0 - fx;
			XFLOAT mfy = (XFLOAT) 1.0 - fy;

			XFLOAT dd00 = mfy * mfx;
			XFLOAT dd01 = mfy *  fx;
			XFLOAT dd10 =  fy * mfx;
			XFLOAT dd11 =  fy *  fx;

			cuda_atomic_add(&g_model_real  [y0 * mdl_x + x0], dd00 * real);
			cuda_atomic_add(&g_model_imag  [y0 * mdl_x + x0], dd00 * imag);
			cuda_atomic_add(&g_model_weight[y0 * mdl_x + x0], dd00 * Fweight);

			cuda_atomic_add(&g_model_real  [y0 * mdl_x + x1], dd01 * real);
			cuda_atomic_add(&g_model_imag  [y0 * mdl_x + x1], dd01 * imag);
			cuda_atomic_add(&g_model_weight[y0 * mdl_x + x1], dd01 * Fweight);

			cuda_atomic_add(&g_model_real  [y1 * mdl_x + x0], dd10 * real);
			cuda_atomic_add(&g_model_imag  [y1 * mdl_x + x0], dd10 * imag);
			cuda_atomic_add(&g_model_weight[y1 * mdl_x + x0], dd10 * Fweight);

			cuda_atomic_add(&g_model_real  [y1 * mdl_x + x1], dd11 * real);
			cuda_atomic_add(&g_model_imag  [y1 * mdl_x + x1], dd11 * imag);
			cuda_atomic_add(&g_model_weight[y1 * mdl_x + x1], dd11 * Fweight);
		}
	}
}

template < bool DATA3D, bool CTF_PREMULTIPLIED >
__global__ void cuda_kernel_backproject3D(
		XFLOAT *g_img_real,
		XFLOAT *g_img_imag,
		XFLOAT *g_trans_x,
		XFLOAT *g_trans_y,
		XFLOAT *g_trans_z,
		XFLOAT* g_weights,
		XFLOAT* g_Minvsigma2s,
		XFLOAT* g_ctfs,
		unsigned long translation_num,
		XFLOAT significant_weight,
		XFLOAT weight_norm,
		XFLOAT *g_eulers,
		XFLOAT *g_model_real,
		XFLOAT *g_model_imag,
		XFLOAT *g_model_weight,
		int max_r,
		int max_r2,
		XFLOAT padding_factor,
		unsigned img_x,
		unsigned img_y,
		unsigned img_z,
		unsigned img_xyz,
		unsigned mdl_x,
		unsigned mdl_y,
		int mdl_inity,
		int mdl_initz)
{
	unsigned tid = threadIdx.x;
	unsigned img = blockIdx.x;
	
	int img_y_half = img_y / 2;
	int img_z_half = img_z / 2;
	
	int max_r2_vol = max_r2 * padding_factor * padding_factor;

	__shared__ XFLOAT s_eulers[9];
	XFLOAT minvsigma2, ctf, img_real, img_imag, Fweight, real, imag, weight;

	if (tid < 9)
		s_eulers[tid] = g_eulers[img*9+tid];

	__syncthreads();

	int pixel_pass_num(0);
	if(DATA3D)
		pixel_pass_num = (ceilf((float)img_xyz/(float)BP_DATA3D_BLOCK_SIZE));
	else
		pixel_pass_num = (ceilf((float)img_xyz/(float)BP_REF3D_BLOCK_SIZE));

	for (unsigned pass = 0; pass < pixel_pass_num; pass++)
    {
		unsigned pixel(0);
		if(DATA3D)
			pixel = (pass * BP_DATA3D_BLOCK_SIZE) + tid;
		else
			pixel = (pass * BP_REF3D_BLOCK_SIZE) + tid;

		if (pixel >= img_xyz)
			continue;

		int x,y,z,xy;

		if(DATA3D)
		{
			z =  floorfracf(pixel, img_x*img_y);
			xy = pixel % (img_x*img_y);
			x =             xy  % img_x;
			y = floorfracf( xy,   img_x);
			
			if (z > img_z_half)
			{
				z = z - img_z;

				if(x==0)
					continue;
			}
		}
		else
		{
			x =             pixel % img_x;
			y = floorfracf( pixel , img_x);
		}
		if (y > img_y_half)
		{
			y = y - img_y;
		}
		
		//WAVG
		minvsigma2 = __ldg(&g_Minvsigma2s[pixel]);
		ctf = __ldg(&g_ctfs[pixel]);
		img_real = __ldg(&g_img_real[pixel]);
		img_imag = __ldg(&g_img_imag[pixel]);
		Fweight = (XFLOAT) 0.0;
		real = (XFLOAT) 0.0;
		imag = (XFLOAT) 0.0;

		XFLOAT temp_real, temp_imag;

		for (unsigned long itrans = 0; itrans < translation_num; itrans++)
		{
			weight = g_weights[img * translation_num + itrans];

			if (weight >= significant_weight)
			{
				if(CTF_PREMULTIPLIED)
				{
					weight = (weight / weight_norm) * minvsigma2;
					Fweight += weight * ctf; // SHWS 13feb2020: from now on when ctf_premultiplied, the ctf array actually contains ctf^2!
				}
				else
				{
					weight = (weight / weight_norm) * ctf * minvsigma2;
					Fweight += weight * ctf;
				}
				
				if(DATA3D)
					translatePixel(x, y, z, g_trans_x[itrans], g_trans_y[itrans], g_trans_z[itrans], img_real, img_imag, temp_real, temp_imag);
				else
					translatePixel(x, y,    g_trans_x[itrans], g_trans_y[itrans],                    img_real, img_imag, temp_real, temp_imag);

				real += temp_real * weight;
				imag += temp_imag * weight;
			}
		}

		//BP
		if (Fweight > (XFLOAT) 0.0)
		{
			// Get logical coordinates in the 3D map

			XFLOAT xp,yp,zp;
			if(DATA3D)
			{
				xp = (s_eulers[0] * x + s_eulers[1] * y + s_eulers[2] * z) * padding_factor;
				yp = (s_eulers[3] * x + s_eulers[4] * y + s_eulers[5] * z) * padding_factor;
				zp = (s_eulers[6] * x + s_eulers[7] * y + s_eulers[8] * z) * padding_factor;
			}
			else
			{
				xp = (s_eulers[0] * x + s_eulers[1] * y ) * padding_factor;
				yp = (s_eulers[3] * x + s_eulers[4] * y ) * padding_factor;
				zp = (s_eulers[6] * x + s_eulers[7] * y ) * padding_factor;
			}
			
			// Only consider pixels that are projected inside the sphere in output coordinates.
			//     --JZ, Oct. 18. 2018			
			if ( ( xp * xp + yp * yp  + zp * zp ) > max_r2_vol)
				continue;
		
			// Only asymmetric half is stored
			if (xp < (XFLOAT) 0.0)
			{
				// Get complex conjugated hermitian symmetry pair
				xp = -xp;
				yp = -yp;
				zp = -zp;
				imag = -imag;
			}

			int x0 = floorf(xp);
			XFLOAT fx = xp - x0;
			int x1 = x0 + 1;

			int y0 = floorf(yp);
			XFLOAT fy = yp - y0;
			y0 -= mdl_inity;
			int y1 = y0 + 1;

			int z0 = floorf(zp);
			XFLOAT fz = zp - z0;
			z0 -= mdl_initz;
			int z1 = z0 + 1;

			XFLOAT mfx = (XFLOAT)1.0 - fx;
			XFLOAT mfy = (XFLOAT)1.0 - fy;
			XFLOAT mfz = (XFLOAT)1.0 - fz;

			XFLOAT dd000 = mfz * mfy * mfx;

			cuda_atomic_add(&g_model_real  [z0 * mdl_x * mdl_y + y0 * mdl_x + x0], dd000 * real);
			cuda_atomic_add(&g_model_imag  [z0 * mdl_x * mdl_y + y0 * mdl_x + x0], dd000 * imag);
			cuda_atomic_add(&g_model_weight[z0 * mdl_x * mdl_y + y0 * mdl_x + x0], dd000 * Fweight);

			XFLOAT dd001 = mfz * mfy *  fx;

			cuda_atomic_add(&g_model_real  [z0 * mdl_x * mdl_y + y0 * mdl_x + x1], dd001 * real);
			cuda_atomic_add(&g_model_imag  [z0 * mdl_x * mdl_y + y0 * mdl_x + x1], dd001 * imag);
			cuda_atomic_add(&g_model_weight[z0 * mdl_x * mdl_y + y0 * mdl_x + x1], dd001 * Fweight);

			XFLOAT dd010 = mfz *  fy * mfx;

			cuda_atomic_add(&g_model_real  [z0 * mdl_x * mdl_y + y1 * mdl_x + x0], dd010 * real);
			cuda_atomic_add(&g_model_imag  [z0 * mdl_x * mdl_y + y1 * mdl_x + x0], dd010 * imag);
			cuda_atomic_add(&g_model_weight[z0 * mdl_x * mdl_y + y1 * mdl_x + x0], dd010 * Fweight);

			XFLOAT dd011 = mfz *  fy *  fx;

			cuda_atomic_add(&g_model_real  [z0 * mdl_x * mdl_y + y1 * mdl_x + x1], dd011 * real);
			cuda_atomic_add(&g_model_imag  [z0 * mdl_x * mdl_y + y1 * mdl_x + x1], dd011 * imag);
			cuda_atomic_add(&g_model_weight[z0 * mdl_x * mdl_y + y1 * mdl_x + x1], dd011 * Fweight);

			XFLOAT dd100 =  fz * mfy * mfx;

			cuda_atomic_add(&g_model_real  [z1 * mdl_x * mdl_y + y0 * mdl_x + x0], dd100 * real);
			cuda_atomic_add(&g_model_imag  [z1 * mdl_x * mdl_y + y0 * mdl_x + x0], dd100 * imag);
			cuda_atomic_add(&g_model_weight[z1 * mdl_x * mdl_y + y0 * mdl_x + x0], dd100 * Fweight);

			XFLOAT dd101 =  fz * mfy *  fx;

			cuda_atomic_add(&g_model_real  [z1 * mdl_x * mdl_y + y0 * mdl_x + x1], dd101 * real);
			cuda_atomic_add(&g_model_imag  [z1 * mdl_x * mdl_y + y0 * mdl_x + x1], dd101 * imag);
			cuda_atomic_add(&g_model_weight[z1 * mdl_x * mdl_y + y0 * mdl_x + x1], dd101 * Fweight);

			XFLOAT dd110 =  fz *  fy * mfx;

			cuda_atomic_add(&g_model_real  [z1 * mdl_x * mdl_y + y1 * mdl_x + x0], dd110 * real);
			cuda_atomic_add(&g_model_imag  [z1 * mdl_x * mdl_y + y1 * mdl_x + x0], dd110 * imag);
			cuda_atomic_add(&g_model_weight[z1 * mdl_x * mdl_y + y1 * mdl_x + x0], dd110 * Fweight);

			XFLOAT dd111 =  fz *  fy *  fx;

			cuda_atomic_add(&g_model_real  [z1 * mdl_x * mdl_y + y1 * mdl_x + x1], dd111 * real);
			cuda_atomic_add(&g_model_imag  [z1 * mdl_x * mdl_y + y1 * mdl_x + x1], dd111 * imag);
			cuda_atomic_add(&g_model_weight[z1 * mdl_x * mdl_y + y1 * mdl_x + x1], dd111 * Fweight);

		}
	}
}


template < bool DATA3D, bool CTF_PREMULTIPLIED >
__global__ void cuda_kernel_backproject3D_SGD(
		AccProjectorKernel projector,
		XFLOAT *g_img_real,
		XFLOAT *g_img_imag,
		XFLOAT *g_trans_x,
		XFLOAT *g_trans_y,
		XFLOAT *g_trans_z,
		XFLOAT* g_weights,
		XFLOAT* g_Minvsigma2s,
		XFLOAT* g_ctfs,
		unsigned long translation_num,
		XFLOAT significant_weight,
		XFLOAT weight_norm,
		XFLOAT *g_eulers,
		XFLOAT *g_model_real,
		XFLOAT *g_model_imag,
		XFLOAT *g_model_weight,
		int max_r,
		int max_r2,
		XFLOAT padding_factor,
		unsigned img_x,
		unsigned img_y,
		unsigned img_z,
		unsigned img_xyz,
		unsigned mdl_x,
		unsigned mdl_y,
		int mdl_inity,
		int mdl_initz)
{
	unsigned tid = threadIdx.x;
	unsigned img = blockIdx.x;
	
	int img_y_half = img_y / 2;
	int img_z_half = img_z / 2;
	
	int max_r2_vol = max_r2 * padding_factor * padding_factor;

	__shared__ XFLOAT s_eulers[9];
	XFLOAT minvsigma2, ctf, img_real, img_imag, Fweight, real, imag, weight;

	if (tid < 9)
		s_eulers[tid] = g_eulers[img*9+tid];

	__syncthreads();

	int pixel_pass_num(0);
	if(DATA3D)
		pixel_pass_num = (ceilf((float)img_xyz/(float)BP_DATA3D_BLOCK_SIZE));
	else
		pixel_pass_num = (ceilf((float)img_xyz/(float)BP_REF3D_BLOCK_SIZE));

	for (unsigned pass = 0; pass < pixel_pass_num; pass++)
    {
		unsigned pixel(0);
		if(DATA3D)
			pixel = (pass * BP_DATA3D_BLOCK_SIZE) + tid;
		else
			pixel = (pass * BP_REF3D_BLOCK_SIZE) + tid;

		if (pixel >= img_xyz)
			continue;

		int x,y,z,xy;

		if(DATA3D)
		{
			z =  floorfracf(pixel, img_x*img_y);
			xy = pixel % (img_x*img_y);
			x =             xy  % img_x;
			y = floorfracf( xy,   img_x);
			
			if (z > img_z_half)
			{
				z = z - img_z;

				if(x==0)
					continue;
			}
		}
		else
		{
			x =             pixel % img_x;
			y = floorfracf( pixel , img_x);
		}
		if (y > img_y_half)
		{
			y = y - img_y;
		}

		XFLOAT ref_real = (XFLOAT) 0.0;
		XFLOAT ref_imag = (XFLOAT) 0.0;

		if(DATA3D)
			projector.project3Dmodel(
				x,y,z,
				s_eulers[0], s_eulers[1], s_eulers[2],
				s_eulers[3], s_eulers[4], s_eulers[5],
				s_eulers[6], s_eulers[7], s_eulers[8],
				ref_real, ref_imag);
		else
			projector.project3Dmodel(
				x,y,
				s_eulers[0], s_eulers[1],
				s_eulers[3], s_eulers[4],
				s_eulers[6], s_eulers[7],
				ref_real, ref_imag);

		//WAVG
		minvsigma2 = __ldg(&g_Minvsigma2s[pixel]);
		ctf = __ldg(&g_ctfs[pixel]);
		img_real = __ldg(&g_img_real[pixel]);
		img_imag = __ldg(&g_img_imag[pixel]);
		Fweight = (XFLOAT) 0.0;
		real = (XFLOAT) 0.0;
		imag = (XFLOAT) 0.0;
		ref_real *= ctf;
		ref_imag *= ctf;

		XFLOAT temp_real, temp_imag;

		for (unsigned long itrans = 0; itrans < translation_num; itrans++)
		{
			weight = g_weights[img * translation_num + itrans];

			if (weight >= significant_weight)
			{
				if(CTF_PREMULTIPLIED)
				{
					weight = (weight / weight_norm) * minvsigma2;
					Fweight += weight * ctf; // SHWS 13feb2020: from now on when ctf_premultiplied, the ctf array actually contains ctf^2!
				}
				else
				{
					weight = (weight / weight_norm) * ctf * minvsigma2;
					Fweight += weight * ctf;
				}
				if(DATA3D)
					translatePixel(x, y, z, g_trans_x[itrans], g_trans_y[itrans], g_trans_z[itrans], img_real, img_imag, temp_real, temp_imag);
				else
					translatePixel(x, y,    g_trans_x[itrans], g_trans_y[itrans],                    img_real, img_imag, temp_real, temp_imag);

				real += (temp_real-ref_real) * weight;
				imag += (temp_imag-ref_imag) * weight;
			}
		}

		//BP
		if (Fweight > (XFLOAT) 0.0)
		{
			// Get logical coordinates in the 3D map

			XFLOAT xp,yp,zp;
			if(DATA3D)
			{
				xp = (s_eulers[0] * x + s_eulers[1] * y + s_eulers[2] * z) * padding_factor;
				yp = (s_eulers[3] * x + s_eulers[4] * y + s_eulers[5] * z) * padding_factor;
				zp = (s_eulers[6] * x + s_eulers[7] * y + s_eulers[8] * z) * padding_factor;
			}
			else
			{
				xp = (s_eulers[0] * x + s_eulers[1] * y ) * padding_factor;
				yp = (s_eulers[3] * x + s_eulers[4] * y ) * padding_factor;
				zp = (s_eulers[6] * x + s_eulers[7] * y ) * padding_factor;
			}
			
			// Only consider pixels that are projected inside the sphere in output coordinates.
			//     --JZ, Nov. 26th 2018			
			if ( ( xp * xp + yp * yp  + zp * zp ) > max_r2_vol)
				continue;
			
			// Only asymmetric half is stored
			if (xp < (XFLOAT) 0.0)
			{
				// Get complex conjugated hermitian symmetry pair
				xp = -xp;
				yp = -yp;
				zp = -zp;
				imag = -imag;
			}

			int x0 = floorf(xp);
			XFLOAT fx = xp - x0;
			int x1 = x0 + 1;

			int y0 = floorf(yp);
			XFLOAT fy = yp - y0;
			y0 -= mdl_inity;
			int y1 = y0 + 1;

			int z0 = floorf(zp);
			XFLOAT fz = zp - z0;
			z0 -= mdl_initz;
			int z1 = z0 + 1;

			XFLOAT mfx = (XFLOAT)1.0 - fx;
			XFLOAT mfy = (XFLOAT)1.0 - fy;
			XFLOAT mfz = (XFLOAT)1.0 - fz;

			XFLOAT dd000 = mfz * mfy * mfx;

			cuda_atomic_add(&g_model_real  [z0 * mdl_x * mdl_y + y0 * mdl_x + x0], dd000 * real);
			cuda_atomic_add(&g_model_imag  [z0 * mdl_x * mdl_y + y0 * mdl_x + x0], dd000 * imag);
			cuda_atomic_add(&g_model_weight[z0 * mdl_x * mdl_y + y0 * mdl_x + x0], dd000 * Fweight);

			XFLOAT dd001 = mfz * mfy *  fx;

			cuda_atomic_add(&g_model_real  [z0 * mdl_x * mdl_y + y0 * mdl_x + x1], dd001 * real);
			cuda_atomic_add(&g_model_imag  [z0 * mdl_x * mdl_y + y0 * mdl_x + x1], dd001 * imag);
			cuda_atomic_add(&g_model_weight[z0 * mdl_x * mdl_y + y0 * mdl_x + x1], dd001 * Fweight);

			XFLOAT dd010 = mfz *  fy * mfx;

			cuda_atomic_add(&g_model_real  [z0 * mdl_x * mdl_y + y1 * mdl_x + x0], dd010 * real);
			cuda_atomic_add(&g_model_imag  [z0 * mdl_x * mdl_y + y1 * mdl_x + x0], dd010 * imag);
			cuda_atomic_add(&g_model_weight[z0 * mdl_x * mdl_y + y1 * mdl_x + x0], dd010 * Fweight);

			XFLOAT dd011 = mfz *  fy *  fx;

			cuda_atomic_add(&g_model_real  [z0 * mdl_x * mdl_y + y1 * mdl_x + x1], dd011 * real);
			cuda_atomic_add(&g_model_imag  [z0 * mdl_x * mdl_y + y1 * mdl_x + x1], dd011 * imag);
			cuda_atomic_add(&g_model_weight[z0 * mdl_x * mdl_y + y1 * mdl_x + x1], dd011 * Fweight);

			XFLOAT dd100 =  fz * mfy * mfx;

			cuda_atomic_add(&g_model_real  [z1 * mdl_x * mdl_y + y0 * mdl_x + x0], dd100 * real);
			cuda_atomic_add(&g_model_imag  [z1 * mdl_x * mdl_y + y0 * mdl_x + x0], dd100 * imag);
			cuda_atomic_add(&g_model_weight[z1 * mdl_x * mdl_y + y0 * mdl_x + x0], dd100 * Fweight);

			XFLOAT dd101 =  fz * mfy *  fx;

			cuda_atomic_add(&g_model_real  [z1 * mdl_x * mdl_y + y0 * mdl_x + x1], dd101 * real);
			cuda_atomic_add(&g_model_imag  [z1 * mdl_x * mdl_y + y0 * mdl_x + x1], dd101 * imag);
			cuda_atomic_add(&g_model_weight[z1 * mdl_x * mdl_y + y0 * mdl_x + x1], dd101 * Fweight);

			XFLOAT dd110 =  fz *  fy * mfx;

			cuda_atomic_add(&g_model_real  [z1 * mdl_x * mdl_y + y1 * mdl_x + x0], dd110 * real);
			cuda_atomic_add(&g_model_imag  [z1 * mdl_x * mdl_y + y1 * mdl_x + x0], dd110 * imag);
			cuda_atomic_add(&g_model_weight[z1 * mdl_x * mdl_y + y1 * mdl_x + x0], dd110 * Fweight);

			XFLOAT dd111 =  fz *  fy *  fx;

			cuda_atomic_add(&g_model_real  [z1 * mdl_x * mdl_y + y1 * mdl_x + x1], dd111 * real);
			cuda_atomic_add(&g_model_imag  [z1 * mdl_x * mdl_y + y1 * mdl_x + x1], dd111 * imag);
			cuda_atomic_add(&g_model_weight[z1 * mdl_x * mdl_y + y1 * mdl_x + x1], dd111 * Fweight);

		}
	}
}


template < bool CTF_PREMULTIPLIED >
__global__ void cuda_kernel_backproject2D_SGD(
		AccProjectorKernel projector,
		XFLOAT *g_img_real,
		XFLOAT *g_img_imag,
		XFLOAT *g_trans_x,
		XFLOAT *g_trans_y,
		XFLOAT* g_weights,
		XFLOAT* g_Minvsigma2s,
		XFLOAT* g_ctfs,
		unsigned long translation_num,
		XFLOAT significant_weight,
		XFLOAT weight_norm,
		XFLOAT *g_eulers,
		XFLOAT *g_model_real,
		XFLOAT *g_model_imag,
		XFLOAT *g_model_weight,
		int max_r,
		int max_r2,
		XFLOAT padding_factor,
		unsigned img_x,
		unsigned img_y,
		unsigned img_xy,
		unsigned mdl_x,
		int mdl_inity)
{
	unsigned tid = threadIdx.x;
	unsigned img = blockIdx.x;

	int img_y_half = img_y / 2;
	int max_r2_out = max_r2 * padding_factor * padding_factor;

	__shared__ XFLOAT s_eulers[4];

	XFLOAT minvsigma2, ctf, img_real, img_imag, Fweight, real, imag, weight;

	if (tid == 0)
		s_eulers[0] = g_eulers[img*9+0];
	else if (tid == 1)
		s_eulers[1] = g_eulers[img*9+1];
	else if (tid == 2)
		s_eulers[2] = g_eulers[img*9+3];
	else if (tid == 3)
		s_eulers[3] = g_eulers[img*9+4];

	__syncthreads();

	int pixel_pass_num(ceilf((float)img_xy/(float)BP_2D_BLOCK_SIZE));

	for (unsigned pass = 0; pass < pixel_pass_num; pass++)
	{
		unsigned pixel = (pass * BP_2D_BLOCK_SIZE) + tid;

		if (pixel >= img_xy)
			continue;

		int x = pixel % img_x;
		int y = (int)floorf( (float)pixel / (float)img_x);

		if (y > img_y_half)
		{
			y -= img_y;
		}

		//WAVG
		minvsigma2 = __ldg(&g_Minvsigma2s[pixel]);
		ctf = __ldg(&g_ctfs[pixel]);
		img_real = __ldg(&g_img_real[pixel]);
		img_imag = __ldg(&g_img_imag[pixel]);
		Fweight = (XFLOAT) 0.0;
		real = (XFLOAT) 0.0;
		imag = (XFLOAT) 0.0;

		XFLOAT temp_real, temp_imag;

		XFLOAT ref_real = (XFLOAT) 0.0;
		XFLOAT ref_imag = (XFLOAT) 0.0;

		projector.project2Dmodel(
			x,y,
			s_eulers[0], s_eulers[1],
			s_eulers[2], s_eulers[3],
			ref_real, ref_imag
		);
		ref_real *= ctf;
		ref_imag *= ctf;

		for (unsigned long itrans = 0; itrans < translation_num; itrans++)
		{
			weight = g_weights[img * translation_num + itrans];

			if (weight >= significant_weight)
			{
				if(CTF_PREMULTIPLIED)
				{
					weight = (weight / weight_norm) * minvsigma2;
					Fweight += weight * ctf; // SHWS 13feb2020: from now on when ctf_premultiplied, the ctf array actually contains ctf^2!
				}
				else
				{
					weight = (weight / weight_norm) * ctf * minvsigma2;
					Fweight += weight * ctf;
				}

				translatePixel(x, y, g_trans_x[itrans], g_trans_y[itrans], img_real, img_imag, temp_real, temp_imag);

				real += (temp_real-ref_real) * weight;
				imag += (temp_imag-ref_imag) * weight;
			}
		}

		if (Fweight > (XFLOAT) 0.0)
		{

			// Get logical coordinates in the 3D map
			XFLOAT xp = (s_eulers[0] * x + s_eulers[1] * y ) * padding_factor;
			XFLOAT yp = (s_eulers[2] * x + s_eulers[3] * y ) * padding_factor;

			// Only consider pixels that are projected inside the allowed circle in output coordinates.
			//     --JZ, Nov. 26th 2018
			if ( ( xp * xp + yp * yp ) > max_r2_out )
				continue;

			// Only asymmetric half is stored
			if (xp < 0)
			{
				// Get complex conjugated hermitian symmetry pair
				xp = -xp;
				yp = -yp;
				imag = -imag;
			}

			int x0 = floorf(xp);
			XFLOAT fx = xp - x0;
			int x1 = x0 + 1;

			int y0 = floorf(yp);
			XFLOAT fy = yp - y0;
			y0 -= mdl_inity;
			int y1 = y0 + 1;

			XFLOAT mfx = (XFLOAT) 1.0 - fx;
			XFLOAT mfy = (XFLOAT) 1.0 - fy;

			XFLOAT dd00 = mfy * mfx;
			XFLOAT dd01 = mfy *  fx;
			XFLOAT dd10 =  fy * mfx;
			XFLOAT dd11 =  fy *  fx;

			cuda_atomic_add(&g_model_real  [y0 * mdl_x + x0], dd00 * real);
			cuda_atomic_add(&g_model_imag  [y0 * mdl_x + x0], dd00 * imag);
			cuda_atomic_add(&g_model_weight[y0 * mdl_x + x0], dd00 * Fweight);

			cuda_atomic_add(&g_model_real  [y0 * mdl_x + x1], dd01 * real);
			cuda_atomic_add(&g_model_imag  [y0 * mdl_x + x1], dd01 * imag);
			cuda_atomic_add(&g_model_weight[y0 * mdl_x + x1], dd01 * Fweight);

			cuda_atomic_add(&g_model_real  [y1 * mdl_x + x0], dd10 * real);
			cuda_atomic_add(&g_model_imag  [y1 * mdl_x + x0], dd10 * imag);
			cuda_atomic_add(&g_model_weight[y1 * mdl_x + x0], dd10 * Fweight);

			cuda_atomic_add(&g_model_real  [y1 * mdl_x + x1], dd11 * real);
			cuda_atomic_add(&g_model_imag  [y1 * mdl_x + x1], dd11 * imag);
			cuda_atomic_add(&g_model_weight[y1 * mdl_x + x1], dd11 * Fweight);
		}
	}
}


/*
 * K2: pixel-parallel back-projection (REF3D, non-SGD).
 *
 * The original cuda_kernel_backproject3D launches one block per orientation and
 * loops that block over all image pixels. In local and global searches a particle
 * has only ~8-48 fine orientations, so its grid is 8-48 blocks of 128 threads on a
 * 24-SM GPU: latency bound, most SMs idle. This variant also tiles the pixels:
 * grid = (ceil(img_xy/block_sz), orientation_num). Each block first compacts the
 * significant translations of its orientation into shared memory in increasing
 * itrans order (so each per-(orientation,pixel) sum is evaluated in the same order
 * and with the same expressions as the original kernel), exits early if there are
 * none, rejects pixels outside max_r before the translation loop, and scatters with
 * the same trilinear float atomics. Results differ from the original kernel only
 * through the order of the global atomic additions.
 *
 * Dynamic shared memory: 3*translation_num XFLOATs.
 */
template < bool CTF_PREMULTIPLIED, int block_sz, bool AGG = false >
__global__ void __launch_bounds__(block_sz) cuda_kernel_backproject3D_tiled(
		const XFLOAT * __restrict__ g_img_real,
		const XFLOAT * __restrict__ g_img_imag,
		const XFLOAT * __restrict__ g_trans_x,
		const XFLOAT * __restrict__ g_trans_y,
		const XFLOAT * __restrict__ g_weights,
		const XFLOAT * __restrict__ g_Minvsigma2s,
		const XFLOAT * __restrict__ g_ctfs,
		unsigned long translation_num,
		XFLOAT significant_weight,
		XFLOAT weight_norm,
		const XFLOAT * __restrict__ g_eulers,
		XFLOAT *g_model_real,
		XFLOAT *g_model_imag,
		XFLOAT *g_model_weight,
		int max_r2,
		XFLOAT padding_factor,
		unsigned img_x,
		unsigned img_y,
		unsigned img_xy,
		unsigned mdl_x,
		unsigned mdl_y,
		int mdl_inity,
		int mdl_initz)
{
	extern __shared__ XFLOAT bp_tiled_smem[];
	XFLOAT *s_w  = bp_tiled_smem;
	XFLOAT *s_tx = &bp_tiled_smem[translation_num];
	XFLOAT *s_ty = &bp_tiled_smem[2*translation_num];
	__shared__ XFLOAT s_eulers[9];
	__shared__ int s_nsig;

	const unsigned tid = threadIdx.x;
	const unsigned img = blockIdx.y;

	if (tid >= 32 && tid < 41)
		s_eulers[tid-32] = g_eulers[(size_t)img*9+tid-32];

	// Ordered compaction of the significant translations (warp 0)
	if (tid < 32)
	{
		int base = 0;
		for (unsigned long t0 = 0; t0 < translation_num; t0 += 32)
		{
			unsigned long itrans = t0 + tid;
			XFLOAT w = (XFLOAT)0.;
			bool sig = false;
			if (itrans < translation_num)
			{
				w = g_weights[(size_t)img * translation_num + itrans];
				sig = (w >= significant_weight);
			}
			unsigned mask = __ballot_sync(0xffffffffu, sig);
			if (sig)
			{
				int pos = base + __popc(mask & ((1u << tid) - 1u));
				s_w [pos] = w / weight_norm;
				s_tx[pos] = g_trans_x[itrans];
				s_ty[pos] = g_trans_y[itrans];
			}
			base += __popc(mask);
		}
		if (tid == 0)
			s_nsig = base;
	}
	__syncthreads();

	const int nsig = s_nsig;
	if (nsig == 0)
		return;

	const unsigned pixel = blockIdx.x * block_sz + tid;
	// BB7 (AGG): no early exits below, so that all 32 lanes of every warp reach the warp-aggregated scatter.
	bool valid = pixel < img_xy;
	if (!AGG && !valid)
		return;
	const unsigned px = valid ? pixel : 0u;

	int x = px % img_x;
	int y = px / img_x;
	if (y > (int)(img_y / 2))
		y = y - img_y;

	XFLOAT xp = (s_eulers[0] * x + s_eulers[1] * y ) * padding_factor;
	XFLOAT yp = (s_eulers[3] * x + s_eulers[4] * y ) * padding_factor;
	XFLOAT zp = (s_eulers[6] * x + s_eulers[7] * y ) * padding_factor;

	const int max_r2_vol = max_r2 * padding_factor * padding_factor;
	// Only consider pixels that are projected inside the sphere in output coordinates.
	// (Independent of the weights, so testing it first does not change the result.)
	if ( ( xp * xp + yp * yp  + zp * zp ) > max_r2_vol)
	{
		if (!AGG) return;
		valid = false;
	}

	XFLOAT Fweight = (XFLOAT) 0.0;
	XFLOAT real = (XFLOAT) 0.0;
	XFLOAT imag = (XFLOAT) 0.0;
	if (valid)
	{
		const XFLOAT minvsigma2 = g_Minvsigma2s[px];
		const XFLOAT ctf = g_ctfs[px];
		XFLOAT img_real = g_img_real[px];
		XFLOAT img_imag = g_img_imag[px];
		for (int i = 0; i < nsig; i++)
		{
			XFLOAT weight;
			if(CTF_PREMULTIPLIED)
			{
				weight = s_w[i] * minvsigma2;
				Fweight += weight * ctf; // the ctf array contains ctf^2 when ctf_premultiplied
			}
			else
			{
				weight = s_w[i] * ctf * minvsigma2;
				Fweight += weight * ctf;
			}
			XFLOAT temp_real, temp_imag;
			translatePixel(x, y, s_tx[i], s_ty[i], img_real, img_imag, temp_real, temp_imag);
			real += temp_real * weight;
			imag += temp_imag * weight;
		}
	}
	valid = valid && (Fweight > (XFLOAT) 0.0);
	if (!AGG && !valid)
		return;

	// Only asymmetric half is stored
	if (xp < (XFLOAT) 0.0)
	{
		// Get complex conjugated hermitian symmetry pair
		xp = -xp;
		yp = -yp;
		zp = -zp;
		imag = -imag;
	}

	int x0 = floorf(xp);
	XFLOAT fx = xp - x0;

	int y0 = floorf(yp);
	XFLOAT fy = yp - y0;
	y0 -= mdl_inity;

	int z0 = floorf(zp);
	XFLOAT fz = zp - z0;
	z0 -= mdl_initz;

	XFLOAT mfx = (XFLOAT)1.0 - fx;
	XFLOAT mfy = (XFLOAT)1.0 - fy;
	XFLOAT mfz = (XFLOAT)1.0 - fz;

	const unsigned mdl_xy = mdl_x * mdl_y;
	const unsigned i000 = z0 * mdl_xy + y0 * mdl_x + x0;
	const unsigned i010 = i000 + mdl_x;
	const unsigned i100 = i000 + mdl_xy;
	const unsigned i110 = i100 + mdl_x;

	if (!AGG)
	{
		XFLOAT dd;
		dd = mfz * mfy * mfx;
		cuda_atomic_add(&g_model_real  [i000], dd * real);
		cuda_atomic_add(&g_model_imag  [i000], dd * imag);
		cuda_atomic_add(&g_model_weight[i000], dd * Fweight);
		dd = mfz * mfy *  fx;
		cuda_atomic_add(&g_model_real  [i000+1], dd * real);
		cuda_atomic_add(&g_model_imag  [i000+1], dd * imag);
		cuda_atomic_add(&g_model_weight[i000+1], dd * Fweight);
		dd = mfz *  fy * mfx;
		cuda_atomic_add(&g_model_real  [i010], dd * real);
		cuda_atomic_add(&g_model_imag  [i010], dd * imag);
		cuda_atomic_add(&g_model_weight[i010], dd * Fweight);
		dd = mfz *  fy *  fx;
		cuda_atomic_add(&g_model_real  [i010+1], dd * real);
		cuda_atomic_add(&g_model_imag  [i010+1], dd * imag);
		cuda_atomic_add(&g_model_weight[i010+1], dd * Fweight);
		dd =  fz * mfy * mfx;
		cuda_atomic_add(&g_model_real  [i100], dd * real);
		cuda_atomic_add(&g_model_imag  [i100], dd * imag);
		cuda_atomic_add(&g_model_weight[i100], dd * Fweight);
		dd =  fz * mfy *  fx;
		cuda_atomic_add(&g_model_real  [i100+1], dd * real);
		cuda_atomic_add(&g_model_imag  [i100+1], dd * imag);
		cuda_atomic_add(&g_model_weight[i100+1], dd * Fweight);
		dd =  fz *  fy * mfx;
		cuda_atomic_add(&g_model_real  [i110], dd * real);
		cuda_atomic_add(&g_model_imag  [i110], dd * imag);
		cuda_atomic_add(&g_model_weight[i110], dd * Fweight);
		dd =  fz *  fy *  fx;
		cuda_atomic_add(&g_model_real  [i110+1], dd * real);
		cuda_atomic_add(&g_model_imag  [i110+1], dd * imag);
		cuda_atomic_add(&g_model_weight[i110+1], dd * Fweight);
		return;
	}

	// BB7 warp aggregation: lanes of a warp that scatter into the same voxel add their contributions (in ascending
	// lane order) before one atomic per voxel. Adjacent pixels share voxels, so this removes most atomics. Only the
	// order of the floating-point additions into each voxel changes, which is already nondeterministic (atomics).
	const unsigned lane = tid & 31u;
	const unsigned idx[8] = { i000, i000 + 1, i010, i010 + 1, i100, i100 + 1, i110, i110 + 1 };
	const XFLOAT dd[8] = { mfz * mfy * mfx, mfz * mfy * fx, mfz * fy * mfx, mfz * fy * fx,
	                        fz * mfy * mfx,  fz * mfy * fx,  fz * fy * mfx,  fz * fy * fx };
#pragma unroll
	for (int k = 0; k < 8; k++)
	{
		const unsigned key = valid ? idx[k] : (0xffffffffu - lane);   // invalid lanes: unique keys, no atomics
		const XFLOAT vr = valid ? dd[k] * real : (XFLOAT)0.0;
		const XFLOAT vi = valid ? dd[k] * imag : (XFLOAT)0.0;
		const XFLOAT vw = valid ? dd[k] * Fweight : (XFLOAT)0.0;
		const unsigned m = __match_any_sync(0xffffffffu, key);
		if (!valid)
			continue;
		const int leader = __ffs(m) - 1;
		XFLOAT sr = (XFLOAT)0.0, si = (XFLOAT)0.0, sw = (XFLOAT)0.0;
		for (unsigned mm = m; mm; mm &= mm - 1)
		{
			const int l = __ffs(mm) - 1;
			sr += __shfl_sync(m, vr, l);
			si += __shfl_sync(m, vi, l);
			sw += __shfl_sync(m, vw, l);
		}
		if ((int)lane == leader)
		{
			cuda_atomic_add(&g_model_real  [key], sr);
			cuda_atomic_add(&g_model_imag  [key], si);
			cuda_atomic_add(&g_model_weight[key], sw);
		}
	}
}

/*
 * BP8: orientation-looped 3D back-projection with a shared-memory voxel accumulator (REF3D, 2D data, non-SGD).
 *
 * The tiled kernel above is bound by L2 reduction throughput when a particle has many significant fine
 * orientations (broad posteriors: ~100 orientations x ~15k pixels x 24 float atomics per particle). Nearby
 * orientations of the same pixel tile scatter into largely the same voxels, so this kernel gives each block an
 * 8x8 pixel tile and loops it over ALL significant orientations of the particle, accumulating the trilinear
 * contributions in a shared-memory hash table keyed by the global voxel index. Entries are added to the
 * global volumes once per block (or when the table fills); contributions that do not find a slot go straight to
 * global atomics. Per (orientation, pixel) the weighted sum over the significant translations, the radius test,
 * the Fweight > 0 test and the trilinear weights use the same expressions and order as the tiled kernel, so only
 * the association of the per-voxel float additions changes (as with any atomic order).
 *
 * Block: BP8_THREADS = 2 groups x 64 pixels (8x8 tile); group g takes every other significant orientation.
 * Translations are compacted per round of BP8_ROUND_ORI(translation_num) orientations in increasing
 * (orientation, itrans) order.
 */
#define BP8_THREADS 128
#define BP8_HASH 2048
#define BP8_CAP_PAIRS 512
#define BP8_EMPTY 0xffffffffu

__device__ __forceinline__ void bp8_scatter(unsigned *s_key, float *s_vr, float *s_vi, float *s_vw, unsigned *s_used,
		unsigned idx, XFLOAT vr, XFLOAT vi, XFLOAT vw, XFLOAT *g_r, XFLOAT *g_i, XFLOAT *g_w)
{
	unsigned h = (idx * 2654435761u) >> (32 - 11); // BP8_HASH = 2^11
	volatile unsigned *vk = s_key;
	for (int probe = 0; probe < 16; probe++)
	{
		unsigned k = vk[h];
		if (k == BP8_EMPTY)
		{
			k = atomicCAS(&s_key[h], BP8_EMPTY, idx);
			if (k == BP8_EMPTY) atomicAdd(s_used, 1u);
		}
		if (k == BP8_EMPTY || k == idx)
		{
			atomicAdd(&s_vr[h], vr);
			atomicAdd(&s_vi[h], vi);
			atomicAdd(&s_vw[h], vw);
			return;
		}
		h = (h + 1) & (BP8_HASH - 1);
	}
	cuda_atomic_add(&g_r[idx], vr);
	cuda_atomic_add(&g_i[idx], vi);
	cuda_atomic_add(&g_w[idx], vw);
}

__device__ __forceinline__ void bp8_flush(unsigned *s_key, float *s_vr, float *s_vi, float *s_vw,
		XFLOAT *g_r, XFLOAT *g_i, XFLOAT *g_w)
{
	for (int h = threadIdx.x; h < BP8_HASH; h += BP8_THREADS)
	{
		const unsigned k = s_key[h];
		if (k != BP8_EMPTY)
		{
			if (s_vr[h] != (XFLOAT)0.) cuda_atomic_add(&g_r[k], s_vr[h]);
			if (s_vi[h] != (XFLOAT)0.) cuda_atomic_add(&g_i[k], s_vi[h]);
			if (s_vw[h] != (XFLOAT)0.) cuda_atomic_add(&g_w[k], s_vw[h]);
		}
		s_key[h] = BP8_EMPTY; s_vr[h] = 0.; s_vi[h] = 0.; s_vw[h] = 0.;
	}
}

template < bool CTF_PREMULTIPLIED >
__global__ void __launch_bounds__(BP8_THREADS) cuda_kernel_backproject3D_bp8(
		const XFLOAT * __restrict__ g_img_real,
		const XFLOAT * __restrict__ g_img_imag,
		const XFLOAT * __restrict__ g_trans_x,
		const XFLOAT * __restrict__ g_trans_y,
		const XFLOAT * __restrict__ g_weights,
		const XFLOAT * __restrict__ g_Minvsigma2s,
		const XFLOAT * __restrict__ g_ctfs,
		unsigned translation_num,
		unsigned orientation_num,
		XFLOAT significant_weight,
		XFLOAT weight_norm,
		const XFLOAT * __restrict__ g_eulers,
		XFLOAT *g_model_real,
		XFLOAT *g_model_imag,
		XFLOAT *g_model_weight,
		int max_r2,
		XFLOAT padding_factor,
		unsigned img_x,
		unsigned img_y,
		unsigned tiles_x,
		unsigned mdl_x,
		unsigned mdl_y,
		int mdl_inity,
		int mdl_initz)
{
	__shared__ unsigned s_key[BP8_HASH];
	__shared__ float s_vr[BP8_HASH], s_vi[BP8_HASH], s_vw[BP8_HASH];
	__shared__ XFLOAT s_pw[BP8_CAP_PAIRS], s_ptx[BP8_CAP_PAIRS], s_pty[BP8_CAP_PAIRS];
	__shared__ unsigned s_po[BP8_CAP_PAIRS];
	__shared__ unsigned s_seg[BP8_CAP_PAIRS + 1];
	__shared__ unsigned s_wc[BP8_THREADS / 32];
	__shared__ unsigned s_n, s_nseg, s_used;

	const unsigned tid = threadIdx.x;
	const unsigned lane = tid & 31u, warp = tid >> 5;
	const unsigned grp = tid >> 6;           // orientation group
	const unsigned p = tid & 63u;            // pixel within the 8x8 tile
	const unsigned tx_ = blockIdx.x % tiles_x, ty_ = blockIdx.x / tiles_x;
	const unsigned px_x = tx_ * 8 + (p & 7u), px_yi = ty_ * 8 + (p >> 3);
	const bool in_img = px_x < img_x && px_yi < img_y;
	const int x = (int)px_x;
	int y = (int)px_yi;
	if (y > (int)(img_y / 2)) y = y - (int)img_y;

	const int max_r2_vol = max_r2 * padding_factor * padding_factor;
	// Conservative tile skip: rotation preserves |(x,y)|, so a pixel with (x^2+y^2)*pad^2 well above max_r2_vol can
	// never pass the per-orientation radius test below.
	const bool maybe_inside = in_img &&
			(XFLOAT)(x * x + y * y) * padding_factor * padding_factor <= (XFLOAT)max_r2_vol * (XFLOAT)1.001 + (XFLOAT)2.;
	if (!__syncthreads_or(maybe_inside))
		return;

	for (int h = tid; h < BP8_HASH; h += BP8_THREADS)
	{
		s_key[h] = BP8_EMPTY; s_vr[h] = 0.; s_vi[h] = 0.; s_vw[h] = 0.;
	}
	if (tid == 0) s_used = 0;

	XFLOAT img_real = 0., img_imag = 0., minvsigma2 = 0., ctf = 0.;
	if (in_img)
	{
		const unsigned px = px_yi * img_x + px_x;
		img_real = g_img_real[px]; img_imag = g_img_imag[px];
		minvsigma2 = g_Minvsigma2s[px]; ctf = g_ctfs[px];
	}
	const unsigned mdl_xy = mdl_x * mdl_y;

	unsigned round_ori = BP8_CAP_PAIRS / translation_num;
	if (round_ori < 1) round_ori = 1;
	for (unsigned o0 = 0; o0 < orientation_num; o0 += round_ori)
	{
		const unsigned o1 = min(orientation_num, o0 + round_ori);
		const unsigned nflat = (o1 - o0) * translation_num;
		if (tid == 0) s_n = 0;
		__syncthreads();
		// Ordered block-wide compaction of the significant (orientation, translation) pairs of this round
		for (unsigned f0 = 0; f0 < nflat; f0 += BP8_THREADS)
		{
			const unsigned f = f0 + tid;
			XFLOAT w = 0.;
			bool sig = false;
			if (f < nflat)
			{
				w = g_weights[(size_t)o0 * translation_num + f];
				sig = (w >= significant_weight);
			}
			const unsigned mask = __ballot_sync(0xffffffffu, sig);
			if (lane == 0) s_wc[warp] = __popc(mask);
			__syncthreads();
			unsigned off = s_n;
			for (unsigned ww = 0; ww < warp; ww++) off += s_wc[ww];
			if (sig)
			{
				const unsigned pos = off + __popc(mask & ((1u << lane) - 1u));
				const unsigned itrans = f % translation_num;
				s_pw [pos] = w / weight_norm;
				s_ptx[pos] = g_trans_x[itrans];
				s_pty[pos] = g_trans_y[itrans];
				s_po [pos] = o0 + f / translation_num;
			}
			__syncthreads();
			if (tid == 0) { unsigned t = 0; for (unsigned ww = 0; ww < BP8_THREADS / 32; ww++) t += s_wc[ww]; s_n += t; }
			__syncthreads();
		}
		const unsigned n = s_n;
		__syncthreads();   // every thread has read s_n before thread 0 may reset it in the next round
		if (n == 0) continue;
		// Segment starts (first pair of each orientation), in order
		if (tid == 0) s_nseg = 0;
		__syncthreads();
		for (unsigned i0 = 0; i0 < n; i0 += BP8_THREADS)
		{
			const unsigned i = i0 + tid;
			const bool st = i < n && (i == 0 || s_po[i] != s_po[i - 1]);
			const unsigned mask = __ballot_sync(0xffffffffu, st);
			if (lane == 0) s_wc[warp] = __popc(mask);
			__syncthreads();
			unsigned off = s_nseg;
			for (unsigned ww = 0; ww < warp; ww++) off += s_wc[ww];
			if (st) s_seg[off + __popc(mask & ((1u << lane) - 1u))] = i;
			__syncthreads();
			if (tid == 0) { unsigned t = 0; for (unsigned ww = 0; ww < BP8_THREADS / 32; ww++) t += s_wc[ww]; s_nseg += t; }
			__syncthreads();
		}
		const unsigned nseg = s_nseg;
		if (tid == 0) s_seg[nseg] = n;
		__syncthreads();

		for (unsigned k = grp; k < nseg; k += 2)
		{
			const unsigned i_begin = s_seg[k], i_end = s_seg[k + 1];
			const unsigned o = s_po[i_begin];
			if (!maybe_inside) continue;
			const XFLOAT e0 = __ldg(&g_eulers[(size_t)o*9+0]), e1 = __ldg(&g_eulers[(size_t)o*9+1]);
			const XFLOAT e3 = __ldg(&g_eulers[(size_t)o*9+3]), e4 = __ldg(&g_eulers[(size_t)o*9+4]);
			const XFLOAT e6 = __ldg(&g_eulers[(size_t)o*9+6]), e7 = __ldg(&g_eulers[(size_t)o*9+7]);
			XFLOAT xp = (e0 * x + e1 * y ) * padding_factor;
			XFLOAT yp = (e3 * x + e4 * y ) * padding_factor;
			XFLOAT zp = (e6 * x + e7 * y ) * padding_factor;
			if ( ( xp * xp + yp * yp  + zp * zp ) > max_r2_vol)
				continue;
			XFLOAT Fweight = (XFLOAT) 0.0, real = (XFLOAT) 0.0, imag = (XFLOAT) 0.0;
			for (unsigned i = i_begin; i < i_end; i++)
			{
				XFLOAT weight;
				if(CTF_PREMULTIPLIED)
				{
					weight = s_pw[i] * minvsigma2;
					Fweight += weight * ctf;
				}
				else
				{
					weight = s_pw[i] * ctf * minvsigma2;
					Fweight += weight * ctf;
				}
				XFLOAT temp_real, temp_imag;
				translatePixel(x, y, s_ptx[i], s_pty[i], img_real, img_imag, temp_real, temp_imag);
				real += temp_real * weight;
				imag += temp_imag * weight;
			}
			if (!(Fweight > (XFLOAT) 0.0))
				continue;
			if (xp < (XFLOAT) 0.0)
			{
				xp = -xp; yp = -yp; zp = -zp; imag = -imag;
			}
			int x0 = floorf(xp); XFLOAT fx = xp - x0;
			int y0 = floorf(yp); XFLOAT fy = yp - y0; y0 -= mdl_inity;
			int z0 = floorf(zp); XFLOAT fz = zp - z0; z0 -= mdl_initz;
			XFLOAT mfx = (XFLOAT)1.0 - fx, mfy = (XFLOAT)1.0 - fy, mfz = (XFLOAT)1.0 - fz;
			const unsigned i000 = z0 * mdl_xy + y0 * mdl_x + x0;
			const unsigned i010 = i000 + mdl_x, i100 = i000 + mdl_xy, i110 = i100 + mdl_x;
			XFLOAT dd;
			dd = mfz * mfy * mfx; bp8_scatter(s_key, s_vr, s_vi, s_vw, &s_used, i000,   dd*real, dd*imag, dd*Fweight, g_model_real, g_model_imag, g_model_weight);
			dd = mfz * mfy *  fx; bp8_scatter(s_key, s_vr, s_vi, s_vw, &s_used, i000+1, dd*real, dd*imag, dd*Fweight, g_model_real, g_model_imag, g_model_weight);
			dd = mfz *  fy * mfx; bp8_scatter(s_key, s_vr, s_vi, s_vw, &s_used, i010,   dd*real, dd*imag, dd*Fweight, g_model_real, g_model_imag, g_model_weight);
			dd = mfz *  fy *  fx; bp8_scatter(s_key, s_vr, s_vi, s_vw, &s_used, i010+1, dd*real, dd*imag, dd*Fweight, g_model_real, g_model_imag, g_model_weight);
			dd =  fz * mfy * mfx; bp8_scatter(s_key, s_vr, s_vi, s_vw, &s_used, i100,   dd*real, dd*imag, dd*Fweight, g_model_real, g_model_imag, g_model_weight);
			dd =  fz * mfy *  fx; bp8_scatter(s_key, s_vr, s_vi, s_vw, &s_used, i100+1, dd*real, dd*imag, dd*Fweight, g_model_real, g_model_imag, g_model_weight);
			dd =  fz *  fy * mfx; bp8_scatter(s_key, s_vr, s_vi, s_vw, &s_used, i110,   dd*real, dd*imag, dd*Fweight, g_model_real, g_model_imag, g_model_weight);
			dd =  fz *  fy *  fx; bp8_scatter(s_key, s_vr, s_vi, s_vw, &s_used, i110+1, dd*real, dd*imag, dd*Fweight, g_model_real, g_model_imag, g_model_weight);
		}
		__syncthreads();
		// Keep the table from saturating: flush when more than 60% of the slots are taken.
		if (s_used > (BP8_HASH * 3) / 5)
		{
			bp8_flush(s_key, s_vr, s_vi, s_vw, g_model_real, g_model_imag, g_model_weight);
			__syncthreads();
			if (tid == 0) s_used = 0;
		}
	}
	__syncthreads();
	bp8_flush(s_key, s_vr, s_vi, s_vw, g_model_real, g_model_imag, g_model_weight);
}

#endif /* CUDA_PB_KERNELS_CUH_ */
