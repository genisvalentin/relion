#ifndef RELION_DIFF2_COARSE_A1_H_
#define RELION_DIFF2_COARSE_A1_H_

#include <cmath>

namespace d2c_a1 {

struct Coefficients
{
    float ref_norm, img_norm, cross;
};

// Factoring the legacy objective, corr/2 * |ref - img / (scale * divisor)|^2:
// corr contains CTF^2 even below the cutoff, but divisor uses 1 there.
// Compare in the original CTF precision, before narrowing to FP32.
template<typename Real>
inline bool coefficients(Real ctf, bool apply_ctf, float scale, Real inv_sigma2,
        Real re, Real im, Coefficients &out)
{
    const Real c = apply_ctf ? ctf : Real(1);
    // A1 is an FP32 tracer, not a numerically robust fallback for extreme inputs.
    // Ordered comparisons also reject NaN and infinity (including raw pixels).
    if (!(scale >= 1e-4f && scale <= 1e4f && std::abs(c) <= 1e4 &&
          inv_sigma2 >= 0 && inv_sigma2 <= 1e12 &&
          std::abs(re) <= 1e8 && std::abs(im) <= 1e8))
        return false;

    const float w = inv_sigma2;
    const Real c2 = c * c;
    const bool ctf_divided = std::abs(c) > 1e-8;
    float corr = w;
    corr *= c2;
    corr *= scale * scale;
    out.ref_norm = .5f * corr;
    out.img_norm = .5f * w * (ctf_divided ? Real(1) : c2);
    out.cross = w * (ctf_divided ? c : c2) * scale;
    // If the legacy preparation underflowed to zero, do not revive that pixel
    // by factoring its image or cross term differently.
    return out.ref_norm != 0.f || (out.img_norm == 0.f && out.cross == 0.f);
}

} // namespace d2c_a1

#endif
