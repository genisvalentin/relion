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
#include "src/acc/cuda/cuda_kernels/i86_shift_table.cuh"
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
	// Warp match was introduced in Volta. On earlier targets use the existing scalar scatter,
	// including its early exits, even when the host selected the aggregation template.
#if defined(__CUDA_ARCH__) && __CUDA_ARCH__ < 700
	constexpr bool aggregate = false;
#else
	constexpr bool aggregate = AGG;
#endif
	// BB7: no early exits when aggregating, so all lanes reach the warp match.
	bool valid = pixel < img_xy;
	if (!aggregate && !valid)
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
		if (!aggregate) return;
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
	if (!aggregate && !valid)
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

	if (!aggregate)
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

#if !defined(__CUDA_ARCH__) || __CUDA_ARCH__ >= 700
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
#endif
}

/*
 * BP8: orientation-looped 3D back-projection with per-pixel run merging (REF3D, 2D data, non-SGD).
 *
 * The tiled kernel above launches one block per (pixel tile, orientation) and is bound by L2 reduction throughput
 * when a particle has many significant fine orientations (broad posteriors: ~100 orientations x ~15k pixels x 24
 * float atomics per particle). Consecutive fine orientations (oversampled children of one coarse orientation)
 * differ by about one fine step, so for most pixels they land in the same 2x2x2 voxel cell. Here each block takes
 * BP8_THREADS consecutive pixels and loops over ALL significant orientations of the particle in order; a thread keeps
 * the eight corner sums of its two most recent voxel cells in registers and only scatters a cell when a third one
 * displaces it, and at the end. Per (orientation, pixel) the weighted sum over the significant translations, the
 * radius test, the Fweight > 0 test and the trilinear weights use the same expressions and order as the tiled kernel;
 * only the association of the per-voxel float additions changes (as with any atomic order).
 *
 * Significant (orientation, translation) pairs are compacted per round of BP8_CAP_PAIRS / translation_num orientations,
 * in increasing (orientation, itrans) order, into shared memory.
 */
#define BP8_THREADS 128
#define BP8_CAP_PAIRS 512
#define BP8_MAX_ROUND_ORI 128
// Two held voxel cells per pixel: consecutive fine orientations often alternate between two cells (psi children).
#ifndef BP8_ONE_CELL
#define BP8_TWO_CELLS
#endif

// Add the eight corner sums of one voxel cell to the volumes. (Warp aggregation as in BB7 does not pay here: after
// run merging, lanes rarely share a voxel, and the match/shuffle traffic made the kernel slower on captured input.)
__device__ __forceinline__ void bp8_scatter_cell(unsigned i000, unsigned mdl_x, unsigned mdl_xy,
		const XFLOAT *acc_r, const XFLOAT *acc_i, const XFLOAT *acc_w, XFLOAT *g_r, XFLOAT *g_i, XFLOAT *g_w)
{
	const unsigned i010 = i000 + mdl_x, i100 = i000 + mdl_xy, i110 = i100 + mdl_x;
	const unsigned idx[8] = { i000, i000 + 1, i010, i010 + 1, i100, i100 + 1, i110, i110 + 1 };
#pragma unroll
	for (int k = 0; k < 8; k++)
	{
		cuda_atomic_add(&g_r[idx[k]], acc_r[k]);
		cuda_atomic_add(&g_i[idx[k]], acc_i[k]);
		cuda_atomic_add(&g_w[idx[k]], acc_w[k]);
	}
}

// I86-S2: TAB = 0 stock (translatePixel per pair), 1 = load the translated pixel from g_tab (i86_shift_table.cuh),
// 2 = load it and also evaluate translatePixel, counting bitwise differences in g_chk = {mismatches, comparisons}.
// I86 slice 6: TAB = 3 = each thread evaluates translatePixel once per translation for its own pixel into dynamic shared
// memory (translation_num * BP8_THREADS float2, launched with that many bytes) and the pair loops read it there; same
// values as the g_tab table (same function and arguments) without the per-pair L2 loads. PACK = stage each significant
// pair's weight and translation index as one 8-byte shared entry (one shared load per pair instead of two).
template < bool CTF_PREMULTIPLIED, int TAB = 0, bool PACK = false >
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
		unsigned img_xy,
		unsigned mdl_x,
		unsigned mdl_y,
		int mdl_inity,
		int mdl_initz,
		const float2 * __restrict__ g_tab = nullptr,
		unsigned long long *g_chk = nullptr,
		const int * __restrict__ g_slot = nullptr,   // I93-P2 (TAB == 4): [T] column slot or -1, then [ncol] slot -> translation
		unsigned ncol = 0)
{
	// slice 6 PACK: s_pw holds (weight, translation index as bits) pairs, read through s_pwt
	__shared__ __align__(8) XFLOAT s_pw[PACK ? 2 * BP8_CAP_PAIRS : BP8_CAP_PAIRS];
	__shared__ XFLOAT s_ptx[BP8_CAP_PAIRS], s_pty[BP8_CAP_PAIRS];
	__shared__ unsigned s_off[BP8_MAX_ROUND_ORI + 1];   // I86-S3: first pair of each orientation of the round, then the total
	__shared__ unsigned s_pt[(TAB != 0 && !PACK) ? BP8_CAP_PAIRS : 1];   // I86-S2: translation index of each pair
	float2 * const s_pwt = reinterpret_cast<float2 *>(s_pw);
	extern __shared__ float2 s_col[];   // slice 6 TAB == 3: [translation_num][BP8_THREADS] translated pixels
	__shared__ XFLOAT s_eul[BP8_MAX_ROUND_ORI * 6];
	__shared__ unsigned s_wc[BP8_THREADS / 32];
	__shared__ unsigned s_n;

	const unsigned tid = threadIdx.x;
	const unsigned lane = tid & 31u, warp = tid >> 5;
	const unsigned pixel = blockIdx.x * BP8_THREADS + tid;
	const bool in_img = pixel < img_xy;
	const unsigned px = in_img ? pixel : 0u;
	const int x = px % img_x;
	int y = px / img_x;
	if (y > (int)(img_y / 2))
		y = y - img_y;

	const int max_r2_vol = max_r2 * padding_factor * padding_factor;
	// Conservative pixel skip: rotation preserves |(x,y)|, so a pixel with (x^2+y^2)*pad^2 well above max_r2_vol never
	// passes the per-orientation radius test below.
	const bool maybe_inside = in_img &&
			(XFLOAT)(x * x + y * y) * padding_factor * padding_factor <= (XFLOAT)max_r2_vol * (XFLOAT)1.001 + (XFLOAT)2.;
	if (!__syncthreads_or(maybe_inside))
		return;

	XFLOAT img_real = 0., img_imag = 0., minvsigma2 = 0., ctf = 0.;
	if (in_img)
	{
		img_real = g_img_real[px]; img_imag = g_img_imag[px];
		minvsigma2 = g_Minvsigma2s[px]; ctf = g_ctfs[px];
	}
	const unsigned mdl_xy = mdl_x * mdl_y;
	unsigned long long nmis = 0, ncmp = 0;   // I86-S2 check mode
	if (TAB == 3 || TAB == 4)
	{
		// this thread's own column only (no barrier needed: each thread reads back only what it wrote). I93-P2 (TAB == 4):
		// only the call's ncol most-used translations get a column slot; the other pairs read the table.
		const unsigned nc = (TAB == 3) ? translation_num : ncol;
		for (unsigned k = 0; k < nc; k++)
		{
			const int ts = (TAB == 3) ? (int)k : __ldg(&g_slot[translation_num + k]);
			if (ts < 0)
				continue;
			const unsigned t = (unsigned)ts;
			XFLOAT tr = (XFLOAT)0., ti = (XFLOAT)0.;
			if (maybe_inside)
				translatePixel(x, y, g_trans_x[t], g_trans_y[t], img_real, img_imag, tr, ti);
			s_col[k * BP8_THREADS + tid] = make_float2(tr, ti);
			if (g_chk != nullptr && g_tab != nullptr && maybe_inside)   // check mode: bitwise against the global table
			{
				const float2 v = g_tab[(size_t)t * img_xy + px];
				nmis += (__float_as_uint(tr) != __float_as_uint(v.x)) || (__float_as_uint(ti) != __float_as_uint(v.y));
				ncmp++;
			}
		}
	}

	// current voxel cell and its eight corner sums
	bool have = false;
	unsigned cur = 0;
	XFLOAT acc_r[8], acc_i[8], acc_w[8];
#pragma unroll
	for (int k = 0; k < 8; k++) { acc_r[k] = 0.; acc_i[k] = 0.; acc_w[k] = 0.; }
#ifdef BP8_TWO_CELLS
	bool have2 = false;
	unsigned cur2 = 0;
	XFLOAT acc2_r[8], acc2_i[8], acc2_w[8];
#pragma unroll
	for (int k = 0; k < 8; k++) { acc2_r[k] = 0.; acc2_i[k] = 0.; acc2_w[k] = 0.; }
#endif

	// blockIdx.y selects a contiguous orientation range (more blocks for small images; merging restarts per range)
	const unsigned ori_begin = (unsigned)(((unsigned long long)orientation_num * blockIdx.y) / gridDim.y);
	const unsigned ori_end   = (unsigned)(((unsigned long long)orientation_num * (blockIdx.y + 1)) / gridDim.y);
	unsigned round_ori = BP8_CAP_PAIRS / translation_num;
	if (round_ori < 1) round_ori = 1;
	if (round_ori > BP8_MAX_ROUND_ORI) round_ori = BP8_MAX_ROUND_ORI;
	for (unsigned o0 = ori_begin; o0 < ori_end; o0 += round_ori)
	{
		const unsigned o1 = min(ori_end, o0 + round_ori);
		const unsigned nflat = (o1 - o0) * translation_num;
		if (tid == 0) s_n = 0;
		for (unsigned e = tid; e < (o1 - o0) * 6; e += BP8_THREADS)
		{
			const unsigned oo = e / 6, c = e % 6;
			s_eul[e] = g_eulers[(size_t)(o0 + oo) * 9 + (c < 2 ? c : (c < 4 ? c + 1 : c + 2))];   // 0,1,3,4,6,7
		}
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
			const unsigned pos = off + __popc(mask & ((1u << lane) - 1u));   // significant entries before f
			if (f < nflat && f % translation_num == 0)
				s_off[f / translation_num] = pos;
			if (sig)
			{
				const unsigned itrans = f % translation_num;
				// I93-P2: column slot, or the table row with the top bit set
				unsigned code = itrans;
				if (TAB == 4)
				{
					const int sl = __ldg(&g_slot[itrans]);
					code = (sl >= 0) ? (unsigned)sl : (0x80000000u | itrans);
				}
				if (PACK)
					s_pwt[pos] = make_float2(w / weight_norm, __uint_as_float(code));
				else
					s_pw [pos] = w / weight_norm;
				if (TAB == 0 || TAB == 2)
				{
					s_ptx[pos] = g_trans_x[itrans];
					s_pty[pos] = g_trans_y[itrans];
				}
				if (TAB != 0 && !PACK)
					s_pt[pos] = code;
			}
			__syncthreads();
			if (tid == 0) { unsigned t = 0; for (unsigned ww = 0; ww < BP8_THREADS / 32; ww++) t += s_wc[ww]; s_n += t; s_off[o1 - o0] = s_n; }
			__syncthreads();
		}

		// Walk the orientations of this round in order (all lanes of a warp at the same orientation). I86-S3: the pair
		// range of each orientation comes from the compaction (s_off) instead of a per-thread scan of the pair list;
		// same orientations, pairs and order.
		for (unsigned o = 0; o < o1 - o0; o++)
		{
			const unsigned i = s_off[o], i_end = s_off[o + 1];
			if (i == i_end)
				continue;

			bool contrib = false;
			unsigned base = 0;
			XFLOAT d_r = 0., d_i = 0., d_w = 0., fx = 0., fy = 0., fz = 0.;
			if (maybe_inside)
			{
				const XFLOAT e0 = s_eul[o*6+0], e1 = s_eul[o*6+1];
				const XFLOAT e3 = s_eul[o*6+2], e4 = s_eul[o*6+3];
				const XFLOAT e6 = s_eul[o*6+4], e7 = s_eul[o*6+5];
				XFLOAT xp = (e0 * x + e1 * y ) * padding_factor;
				XFLOAT yp = (e3 * x + e4 * y ) * padding_factor;
				XFLOAT zp = (e6 * x + e7 * y ) * padding_factor;
				if ( ( xp * xp + yp * yp  + zp * zp ) <= max_r2_vol)
				{
					XFLOAT Fweight = (XFLOAT) 0.0, real = (XFLOAT) 0.0, imag = (XFLOAT) 0.0;
					unsigned j = i;
					if (TAB != 0)
					{
						// I86-S2: issue the table loads of four pairs before using them (memory-level parallelism; the
						// loop is latency-bound at this kernel's occupancy). Same pair order and operations as below.
						for (; j + 4 <= i_end; j += 4)
						{
							float2 v[4];
							XFLOAT pw[4];
#pragma unroll
							for (int u = 0; u < 4; u++)
							{
								unsigned it;
								if (PACK) { const float2 e = s_pwt[j + u]; pw[u] = e.x; it = __float_as_uint(e.y); }
								else      it = s_pt[j + u];
								if (TAB == 4)   // warp-uniform: every lane reads the same pair
									v[u] = (it & 0x80000000u) ? g_tab[(size_t)(it & 0x7fffffffu) * img_xy + px] : s_col[it * BP8_THREADS + tid];
								else
									v[u] = (TAB == 3) ? s_col[it * BP8_THREADS + tid] : g_tab[(size_t)it * img_xy + px];
							}
#pragma unroll
							for (int u = 0; u < 4; u++)
							{
								if (!PACK)
									pw[u] = s_pw[j + u];
								XFLOAT weight;
								if(CTF_PREMULTIPLIED)
								{
									weight = pw[u] * minvsigma2;
									Fweight += weight * ctf;
								}
								else
								{
									weight = pw[u] * ctf * minvsigma2;
									Fweight += weight * ctf;
								}
								if (TAB == 2)
								{
									XFLOAT cr, ci;
									translatePixel(x, y, s_ptx[j + u], s_pty[j + u], img_real, img_imag, cr, ci);
									nmis += (__float_as_uint(cr) != __float_as_uint(v[u].x)) || (__float_as_uint(ci) != __float_as_uint(v[u].y));
									ncmp++;
								}
								real += v[u].x * weight;
								imag += v[u].y * weight;
							}
						}
					}
					for (; j < i_end; j++)
					{
						XFLOAT pwj;
						unsigned itj = 0;
						if (PACK) { const float2 e = s_pwt[j]; pwj = e.x; itj = __float_as_uint(e.y); }
						else      pwj = s_pw[j];
						XFLOAT weight;
						if(CTF_PREMULTIPLIED)
						{
							weight = pwj * minvsigma2;
							Fweight += weight * ctf;
						}
						else
						{
							weight = pwj * ctf * minvsigma2;
							Fweight += weight * ctf;
						}
						XFLOAT temp_real, temp_imag;
						if (TAB == 0)
							translatePixel(x, y, s_ptx[j], s_pty[j], img_real, img_imag, temp_real, temp_imag);
						else
						{
							if (!PACK)
								itj = s_pt[j];
							const float2 v = (TAB == 4) ? ((itj & 0x80000000u) ? g_tab[(size_t)(itj & 0x7fffffffu) * img_xy + px] : s_col[itj * BP8_THREADS + tid])
							                            : ((TAB == 3) ? s_col[itj * BP8_THREADS + tid] : g_tab[(size_t)itj * img_xy + px]);
							temp_real = v.x;
							temp_imag = v.y;
							if (TAB == 2)
							{
								XFLOAT cr, ci;
								translatePixel(x, y, s_ptx[j], s_pty[j], img_real, img_imag, cr, ci);
								nmis += (__float_as_uint(cr) != __float_as_uint(v.x)) || (__float_as_uint(ci) != __float_as_uint(v.y));
								ncmp++;
							}
						}
						real += temp_real * weight;
						imag += temp_imag * weight;
					}
					if (Fweight > (XFLOAT) 0.0)
					{
						if (xp < (XFLOAT) 0.0)
						{
							xp = -xp; yp = -yp; zp = -zp; imag = -imag;
						}
						int x0 = floorf(xp); fx = xp - x0;
						int y0 = floorf(yp); fy = yp - y0; y0 -= mdl_inity;
						int z0 = floorf(zp); fz = zp - z0; z0 -= mdl_initz;
						base = z0 * mdl_xy + y0 * mdl_x + x0;
						d_r = real; d_i = imag; d_w = Fweight;
						contrib = true;
					}
				}
			}
			if (contrib)
			{
				const XFLOAT mfx = (XFLOAT)1.0 - fx, mfy = (XFLOAT)1.0 - fy, mfz = (XFLOAT)1.0 - fz;
				const XFLOAT dd[8] = { mfz * mfy * mfx, mfz * mfy * fx, mfz * fy * mfx, mfz * fy * fx,
				                        fz * mfy * mfx,  fz * mfy * fx,  fz * fy * mfx,  fz * fy * fx };
#ifdef BP8_TWO_CELLS
				if (have2 && base == cur2 && base != cur)
				{
#pragma unroll
					for (int k = 0; k < 8; k++) { acc2_r[k] += dd[k] * d_r; acc2_i[k] += dd[k] * d_i; acc2_w[k] += dd[k] * d_w; }
				}
				else
				{
					if (have && base != cur)
					{
						// current cell becomes the second one; the old second one is scattered
						if (have2) bp8_scatter_cell(cur2, mdl_x, mdl_xy, acc2_r, acc2_i, acc2_w, g_model_real, g_model_imag, g_model_weight);
#pragma unroll
						for (int k = 0; k < 8; k++) { acc2_r[k] = acc_r[k]; acc2_i[k] = acc_i[k]; acc2_w[k] = acc_w[k]; acc_r[k] = 0.; acc_i[k] = 0.; acc_w[k] = 0.; }
						cur2 = cur; have2 = true;
					}
#pragma unroll
					for (int k = 0; k < 8; k++) { acc_r[k] += dd[k] * d_r; acc_i[k] += dd[k] * d_i; acc_w[k] += dd[k] * d_w; }
					cur = base; have = true;
				}
#else
				if (have && base != cur)
				{
					bp8_scatter_cell(cur, mdl_x, mdl_xy, acc_r, acc_i, acc_w, g_model_real, g_model_imag, g_model_weight);
#pragma unroll
					for (int k = 0; k < 8; k++) { acc_r[k] = 0.; acc_i[k] = 0.; acc_w[k] = 0.; }
				}
#pragma unroll
				for (int k = 0; k < 8; k++) { acc_r[k] += dd[k] * d_r; acc_i[k] += dd[k] * d_i; acc_w[k] += dd[k] * d_w; }
				cur = base; have = true;
#endif
			}
		}
		__syncthreads();   // all lanes done with this round's pairs before they are overwritten
	}
	if (have) bp8_scatter_cell(cur, mdl_x, mdl_xy, acc_r, acc_i, acc_w, g_model_real, g_model_imag, g_model_weight);
#ifdef BP8_TWO_CELLS
	if (have2) bp8_scatter_cell(cur2, mdl_x, mdl_xy, acc2_r, acc2_i, acc2_w, g_model_real, g_model_imag, g_model_weight);
#endif
	if ((TAB == 2 || TAB == 3 || TAB == 4) && ncmp > 0)
	{
		atomicAdd(&g_chk[0], nmis);
		atomicAdd(&g_chk[1], ncmp);
	}
}

// I93-P2: column slots of one BP8 call for TAB == 4. Counts the significant pairs of every translation and gives the
// K most used (ties: lower translation index first) a slot; g_slot[t] = slot or -1, g_slot[T + k] = translation of slot k
// or -1. One block; T <= BP8_CAP_PAIRS.
__global__ void cuda_kernel_bp8_topk(const XFLOAT * __restrict__ g_weights, unsigned translation_num, unsigned orientation_num,
		XFLOAT significant_weight, unsigned K, int *g_slot)
{
	__shared__ unsigned cnt[BP8_CAP_PAIRS];
	const unsigned T = translation_num;
	for (unsigned t = threadIdx.x; t < T; t += blockDim.x) cnt[t] = 0u;
	for (unsigned k = threadIdx.x; k < K; k += blockDim.x) g_slot[T + k] = -1;
	__syncthreads();
	const size_t n = (size_t)orientation_num * T;
	for (size_t f = threadIdx.x; f < n; f += blockDim.x)
		if (g_weights[f] >= significant_weight)
			atomicAdd(&cnt[f % T], 1u);
	__syncthreads();
	for (unsigned t = threadIdx.x; t < T; t += blockDim.x)
	{
		const unsigned c = cnt[t];
		unsigned r = 0;
		for (unsigned u = 0; u < T; u++) { const unsigned cu = cnt[u]; r += (cu > c) || (cu == c && u < t); }
		const int sl = (c > 0u && r < K) ? (int)r : -1;
		g_slot[t] = sl;
		if (sl >= 0) g_slot[T + sl] = (int)t;
	}
}

#endif /* CUDA_PB_KERNELS_CUH_ */
