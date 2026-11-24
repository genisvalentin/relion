#include "i21_capture_format.h"
#include <cassert>
int main(){std::vector<uint8_t>x{0,1,255};i21::write("/tmp/i21-roundtrip.bin",x);assert(i21::read("/tmp/i21-roundtrip.bin")==x);bool threw=false;try{i21::write("/tmp/i21-cap.bin",x,2);}catch(...){threw=true;}assert(threw);}
