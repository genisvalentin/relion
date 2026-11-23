#include <cmath>
#include <cstdio>
#include <limits>
#include <initializer_list>

#include "src/acc/cuda/diff2_coarse_a1.h"

int main()
{
    using d2c_a1::Coefficients;
    const double near_cutoff = std::nextafter(1e-8, 1.0);
    for (double ctf : {0., 1e-8, -1e-8, near_cutoff, -near_cutoff, .63, -.3, 1.})
    for (float scale : {.27f, 1.f, 3.8f})
    for (double weight : {0., .67, 6.5})
    for (bool apply_ctf : {false, true})
    {
        const double c = apply_ctf ? ctf : 1.;
        const float re = 1.3f, im = -.8f;
        Coefficients f;
        if (!d2c_a1::coefficients<double>(ctf, apply_ctf, scale, weight, re, im, f))
            return 1;

        // Legacy host preparation, followed by direct squared distance. Check the
        // absolute score (including the image-only term), not just relative scores.
        float corr = weight;
        corr *= c * c;
        corr *= scale * scale;
        float inverse = 1.0 / scale;
        if (std::abs(c) > 1e-8)
            inverse /= c;
        for (float phase : {-2.5f, 0.f, 1.12f})
        {
            const double co = std::cos(phase), si = std::sin(phase);
            const double tr = re * co - im * si, ti = im * co + re * si;
            for (auto ref : {0., .34, 1.3})
            {
                const double ri = ref * -.27;
                const double dr = ref - tr * inverse, di = ri - ti * inverse;
                const double legacy = .5 * corr * (dr * dr + di * di);
                const double a1 = f.ref_norm * (ref * ref + ri * ri)
                    + f.img_norm * (tr * tr + ti * ti) - f.cross * (ref * tr + ri * ti);
                const double bound = 5e-7 * (legacy + corr * (ref * ref + ri * ri));
                if (!(std::abs(legacy - a1) <= bound))
                {
                    std::fprintf(stderr, "ctf %.17g scale %g legacy %.17g A1 %.17g (bound %g)\n",
                            c, scale, legacy, a1, bound);
                    return 1;
                }
            }
        }
    }

    Coefficients f;
    const float inf = std::numeric_limits<float>::infinity();
    const float nan = std::numeric_limits<float>::quiet_NaN();
    if (d2c_a1::coefficients<double>(1., true, 0.f, 1., 1., 1., f) ||
        d2c_a1::coefficients<double>(1., true, -1.f, 1., 1., 1., f) ||
        d2c_a1::coefficients<double>(1., true, inf, 1., 1., 1., f) ||
        d2c_a1::coefficients<double>(1., true, 1.f, -1., 1., 1., f) ||
        d2c_a1::coefficients<double>(1., true, 1.f, 1., inf, 1., f) ||
        d2c_a1::coefficients<double>(nan, true, 1.f, 1., 1., 1., f) ||
        !d2c_a1::coefficients<double>(nan, false, 1.f, 1., 1., 1., f))
    {
        std::fprintf(stderr, "A1 accepted unsupported inputs or rejected inactive CTF\n");
        return 1;
    }
    return 0;
}
