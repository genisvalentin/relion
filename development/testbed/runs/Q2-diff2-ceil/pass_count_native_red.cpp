#include <climits>
#include <cstdio>
#define __device__
template< typename T1, typename T2 >
static inline
__device__ int ceilfracf(T1 a, T2 b)
{
//	return __float2int_ru(__fdividef( (float)a, (float)b ) );
	return (int)(a/b + 1);
}
struct Case { unsigned size, stride, expected; };
int main(){const Case cases[] = {
		{0, 128, 0}, {1, 128, 1}, {127, 128, 1}, {128, 128, 1},
		{129, 128, 2}, {256, 128, 2}, {256, 256, 1}, {512, 256, 2},
		{63, 32, 2}, {64, 32, 2}, {65, 32, 3},
		{INT_MAX - 127u, 128, 16777215}, {INT_MAX, 128, 16777216},
		{INT_MAX, 1, INT_MAX}, {UINT_MAX, 256, 16777216}, {UINT_MAX, 1, UINT_MAX}
	};
unsigned failures=0;
for(const Case &c: cases){unsigned got=ceilfracf(c.size,c.stride); if(got!=c.expected){std::printf("size=%u stride=%u: got %u, expected %u\n",c.size,c.stride,got,c.expected); ++failures;}}
return failures!=0;
}
