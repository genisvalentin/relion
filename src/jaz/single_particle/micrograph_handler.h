/***************************************************************************
 *
 * Author: "Jasenko Zivanov"
 * MRC Laboratory of Molecular Biology
 *
 * This program is free software; you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation; either version 2 of the License, or
 * (at your option) any later version.
 *
 * This program is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 * GNU General Public License for more details.
 *
 * This complete copyright notice must be included in any revised version of the
 * source code. Additional authorship citations may be added, but existing
 * author citations must be preserved.
 ***************************************************************************/

#ifndef MICROGRAPH_HANDLER_H
#define MICROGRAPH_HANDLER_H

#include <string>
#include <map>
#include <memory>
#include <mutex>
#include <vector>

#include <src/jaz/gravis/t2Vector.h>
#include <src/jaz/single_particle/parallel_ft.h>

#include <src/micrograph_model.h>
#include <src/image.h>

class ScratchMovieStager;

// POL-M11: one read-only gain reference per file and process, shared by all
// micrograph workers (each worker used to hold its own 512 MB double copy),
// with its zero-gain pixel list and an optional exact single-precision copy.
struct MovieGain
{
	Image<RFLOAT> img;
	std::vector<long> zeros;      // pixels with gain == 0 (defects)
	std::vector<float> f;         // float copy (valid if fExact)
	bool fExact = false;
	bool fReady = false;
	std::mutex fMutex;

	const float* floatCopy(int threads); // NULL unless every value is a float
};

class MicrographHandler
{
	public:

	MicrographHandler();
	

		int nr_omp_threads, firstFrame, lastFrame;
		double movie_angpix, coords_angpix, data_angpix, hotCutoff;
		int eer_upsampling, eer_grouping;
	
		bool debug, saveMem, ready;
	
		std::string corrMicFn;
	
		gravis::t2Vector<int> micrograph_size;

		// POL-M09: optional node-local scratch staging of movies (shared by
		// all copies of this handler); null = read movies in place.
		std::shared_ptr<ScratchMovieStager> stager;

		// POL-M10: wall time spent in loadMovie decoding (read + gain/defect)
		// and in particle extraction + forward FFT, for phase reports.
		double timeRead = 0.0, timeExtract = 0.0;

	// drop this handler's hold on its current staged movie
	void releaseMovieLease();


	// initialise corrected/uncorrected micrograph dictionary, then
	// load first movie (or read corrected_micrographs.star) to obtain:
	//   fc, micrograph_xsize, micrograph_ysize, motionEstimator.dosePerFrame
	void init(
		// in:
		const std::vector<MetaDataTable>& mdts,
		bool verb,
		int nr_omp_threads,
		// out:
		int& fc,
		double& dosePerFrame,
		std::string& metaFn);

	void validatePixelSize(RFLOAT angpix) const;

	// remove movies from the list for which either the meta-star or the movie itself is missing
	std::vector<MetaDataTable> cullMissingMovies(
		const std::vector<MetaDataTable>& mdts, int verb);

	// find the greatest number of frames available in all micrographs
	void findLowestFrameCount(
		const std::vector<MetaDataTable>& mdts, int verb);

	// find all movies of sufficient length
	std::vector<MetaDataTable> findLongEnoughMovies(
		const std::vector<MetaDataTable>& mdts,
		int fc, int verb);

	// load a movie and extract all particles
	// returns a per-particle vector of per-frame images of size (s/2+1) x s
	std::vector<std::vector<Image<Complex>>> loadMovie(
		const MetaDataTable& mdt, int s, double angpix, 
		std::vector<ParFourierTransformer>& fts,
		const std::vector<std::vector<gravis::d2Vector>>* offsets_in = 0,
		std::vector<std::vector<gravis::d2Vector>>* offsets_out = 0,
		double data_angpix = -1,
		int single_frame_relative_index = -1); // if this isn't negative, return a single frame for all particles

	/* Write the initial tracks of particles at 'pos' into 'tracks_out' 
	   (by interpolating  the polynomial motionCor2 model).
	   If 'unregGlob' is set, also write the global component of motion into 'globalComponent_out'.*/
	void loadInitialTracks(
		const MetaDataTable& mdt, 
		double angpix, 
		const std::vector<gravis::d2Vector>& pos,
		std::vector<std::vector<gravis::d2Vector>>& tracks_out,
		bool unregGlob, 
		std::vector<gravis::d2Vector>& globalComponent_out);

	// POL-M11: loadMovie's metadata/gain/defect/staging preamble. After it
	// returns, gainRef()/defectMask() hold this movie's corrections.
	bool prepareMovieSource(
		const MetaDataTable& mdt, FileName& readFn,
		bool& hasGain, bool& hasDefect, bool& isEER);

	Image<RFLOAT>& gainRef() { return lastGain->img; }
	// canonical (metadata) movie filename of the last prepared movie, independent of staging
	const std::string& canonicalMovieName() const { return last_movieFn; }
	// changes whenever the defect mask is rebuilt or augmented (process-wide unique)
	long defectMaskGeneration() const { return defectMaskGen; }
	MovieGain* gainEntry() { return lastGain.get(); }
	const std::string& gainFilename() const { return last_gainFn; }
	MultidimArray<bool>& defectMask() { return lastDefectMask; }

	std::string getMicrographMetadataFilename(
			const MetaDataTable& mdt,
			bool die_on_error);

	Micrograph loadMicrographMetadata(
			const MetaDataTable& mdt,
			bool die_on_error);

	std::string getMovieFilename(
			const MetaDataTable& mdt, bool die_on_error = true);
	
	std::string getMetaName(
			std::string micName, bool die_on_error = true);

	protected:

		std::shared_ptr<MovieGain> lastGain;

		static std::shared_ptr<MovieGain> sharedGain(const std::string& fn);
		static void findZeroGain(MovieGain& g);
		MultidimArray<bool> lastDefectMask;
		std::string last_gainFn, last_movieFn;
		long defectMaskGen = 0;
		static long nextDefectMaskGeneration();

		// NEON CPU transfer: --sbs requests every frame separately. Keep the
		// parsed per-movie metadata and the gain-combined defect mask for the
		// current movie only (no decoded frames). Plain values: per-worker
		// copies of this handler (POL-M05 A) stay independent.
		std::string cached_metaFn, cached_movieFn, cached_gainFn;
		bool cached_hasDefect, cached_isEER, cached_maskNeedsGain;
		int cached_eerUpsampling, cached_eerGrouping;

		std::shared_ptr<void> movieLease;
		std::string leasedMetaFn, leasedReadFn;
	
		std::map<std::string, std::string> mic2meta;

	void loadInitial(
			const std::vector<MetaDataTable>& mdts, bool verb,
			int& fc, double& dosePerFrame, std::string& metaFn);

	int determineFrameCount(
			const MetaDataTable& mdt);

	bool isMoviePresent(
			const MetaDataTable& mdt, bool die_on_error = true);
};

#endif
