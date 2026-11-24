#ifndef RELION_Q5_FOURIER_READBACK_SLOT_H
#define RELION_Q5_FOURIER_READBACK_SLOT_H

#include <cstddef>
#include <stdexcept>

namespace q5_fourier_readback {
enum class Mode { Transient, Pageable, Pinned };

// Owned by one submitting worker invocation; never shared or owned by AccPtr.
template<class Ops>
class Slot
{
public:
    Slot(Mode mode, std::size_t cap) : mode_(mode), cap_(cap) {}
    Slot(const Slot &) = delete;
    Slot &operator=(const Slot &) = delete;
    ~Slot()
    {
        // An error may report earlier asynchronous work, not prove the copy
        // was never queued. If still unconfirmed, leave the buffer allocated.
        if (data_ && (!pending_ || Ops::drain(stream_))) Ops::release(mode_, data_);
    }

    void *acquire(std::size_t bytes)
    {
        if (pending_ || mode_ == Mode::Transient || !bytes || bytes > cap_) return nullptr;
        if (bytes > capacity_)
        {
            if (data_) Ops::release(mode_, data_);
            data_ = nullptr;
            capacity_ = 0;
            data_ = Ops::allocate(mode_, bytes);
            if (data_) capacity_ = bytes;
        }
        return data_;
    }

    void copyAndWait(const void *device, std::size_t bytes, typename Ops::Stream stream)
    {
        if (pending_ || !data_ || !bytes || bytes > capacity_)
            throw std::logic_error("Q5 Fourier readback without an available slot");
        stream_ = stream;
        pending_ = true;
        Ops::copy(data_, device, bytes, stream);
        Ops::wait(stream);
        pending_ = false;
    }

private:
    typename Ops::Stream stream_{};
    bool pending_ = false;
    Mode mode_;
    std::size_t cap_;
    void *data_ = nullptr;
    std::size_t capacity_ = 0;
};
}
#endif
