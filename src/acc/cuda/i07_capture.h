#ifndef RELION_I07_CAPTURE_H
#define RELION_I07_CAPTURE_H

#include <cstdint>
#include <cstdlib>
#include <fstream>
#include <iomanip>
#include <string>
#include <vector>

namespace i07 {
// Calibration pilot: first eight particle IDs, likelihood passes only.
// Each record uses the producing stream and never replaces the GPU buffers.
class Capture
{
    std::string prefix;
public:
    Capture(bool eligible, long particle, int iteration, int half, bool fine = false)
    {
        static const char *coarse_dir = std::getenv("RELION_I07_CAPTURE_DIR");
        static const char *fine_dir = std::getenv("RELION_I07_FINE_CAPTURE_DIR");
        const char *dir = fine ? fine_dir : coarse_dir;
        if (!dir || !*dir || !eligible || particle < 0 || particle >= 8)
            return;
        const char *rank = std::getenv("OMPI_COMM_WORLD_RANK");
        prefix = std::string(dir) + "/r" + (rank ? rank : "0") + "_it" + std::to_string(iteration)
            + "_h" + std::to_string(half) + "_p" + std::to_string(particle);
    }
    explicit operator bool() const { return !prefix.empty(); }

    template<class T>
    void host(const char *name, const T *p, size_t n) const
    {
        std::ofstream out(prefix + "." + name, std::ios::binary);
        out.write(reinterpret_cast<const char *>(p), n * sizeof(T));
        out.close();
        if (!out)
            REPORT_ERROR("I07 cannot write " + prefix + "." + name);
    }
    template<class T>
    void device(const char *name, const T *p, size_t n, cudaStream_t stream) const
    {
        // bool is represented by one byte in this capture format; vector<bool>
        // is bit-packed and cannot be a CUDA destination.
        std::vector<std::uint8_t> data(n * sizeof(T));
        HANDLE_ERROR(cudaMemcpyAsync(data.data(), p, data.size(), cudaMemcpyDeviceToHost, stream));
        HANDLE_ERROR(cudaStreamSynchronize(stream));
        host(name, data.data(), data.size());
    }
    void complete(size_t directions, size_t psi, size_t trans, double sum, double max,
                  size_t argmax, double fraction, long long cap, size_t count = 0,
                  size_t jobs = 0, size_t rot_children = 0, size_t trans_children = 0,
                  double cutoff = 0, bool local_prior = false) const
    {
        // Written last: readers require this completion receipt.
        std::ofstream out(prefix + ".json");
        out << std::setprecision(17) << "{\"directions\":" << directions << ",\"psi\":" << psi
            << ",\"translations\":" << trans << ",\"sum\":" << sum << ",\"max\":" << max
            << ",\"argmax\":" << argmax << ",\"fraction\":" << fraction << ",\"cap\":" << cap;
        if (count)
            out << ",\"count\":" << count << ",\"jobs\":" << jobs << ",\"rot_children\":" << rot_children
                << ",\"trans_children\":" << trans_children << ",\"cutoff\":" << cutoff
                << ",\"local_prior\":" << (local_prior ? "true" : "false");
        out << "}\n";
        out.close();
        if (!out)
            REPORT_ERROR("I07 cannot write completion receipt " + prefix);
    }
};
}
#endif
