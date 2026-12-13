#include "src/acc/data_types.h"

namespace {
const void *tracked = nullptr;
size_t copies = 0, bytes = 0;
}

extern "C" void *__real_memcpy(void *, const void *, size_t);
extern "C" void *__wrap_memcpy(void *dst, const void *src, size_t len)
{
    if (src == tracked && len != 0)
    {
        ++copies;
        bytes += len;
    }
    return __real_memcpy(dst, src, len);
}

int main()
{
    // Non-square stack: preserve x/y/z separately from the full n*z*y*x size.
    MultidimArray<RFLOAT> source;
    source.resize(2, 3, 17, 23);
    source.initConstant(0.25);
    tracked = source.data;
    AccPtrFactory factory;
    AccDataTypes::Image<XFLOAT> from_lvalue(source, factory);
    const MultidimArray<RFLOAT> &const_source = source;
    AccDataTypes::Image<XFLOAT> from_const_lvalue(const_source, factory);
    for (auto *acc : {&from_lvalue, &from_const_lvalue})
    {
        if (acc->getx() != 23 || acc->gety() != 17 || acc->getz() != 3 ||
            acc->getxyz() != source.nzyxdim || acc->getHostPtr() != nullptr ||
            acc->getDevicePtr() != nullptr)
        {
            std::fprintf(stderr, "Shape, size or storage semantics changed\n");
            return 2;
        }
    }
    std::printf("source-to-temporary memcpy calls=%zu bytes=%zu\n", copies, bytes);
    return copies != 0;
}
