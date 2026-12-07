#ifndef RELION_I07_CAPTURE_H
#define RELION_I07_CAPTURE_H

#include <cstdint>
#include <cstdlib>
#include <fstream>
#include <iomanip>
#include <string>
#include <vector>

namespace i07 {
// Calibration pilot: first eight particle IDs, likelihood coarse pass only.
// Each record uses the producing stream and never replaces the GPU buffers.
class CoarseCapture
{
    std::string prefix;
public:
    CoarseCapture(bool eligible, long particle, int iteration, int half)
    {
        static const char *dir = std::getenv("RELION_I07_CAPTURE_DIR");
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
                  size_t argmax, double fraction, long long cap) const
    {
        // Written last: readers require this completion receipt.
        std::ofstream out(prefix + ".json");
        out << std::setprecision(17) << "{\"directions\":" << directions << ",\"psi\":" << psi
            << ",\"translations\":" << trans << ",\"sum\":" << sum << ",\"max\":" << max
            << ",\"argmax\":" << argmax << ",\"fraction\":" << fraction << ",\"cap\":" << cap << "}\n";
        out.close();
        if (!out)
            REPORT_ERROR("I07 cannot write completion receipt " + prefix);
    }
};
}
#endif
