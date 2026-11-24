#include "../src/acc/i21_capture_format.h"
#include <cassert>
#include <fstream>
int main(){std::vector<uint8_t>x{0,1,255};i21::write("/tmp/i21-roundtrip.bin",x);assert(i21::read("/tmp/i21-roundtrip.bin")==x);bool threw=false;try{i21::write("/tmp/i21-cap.bin",x,2);}catch(...){threw=true;}assert(threw);threw=false;try{i21::read("/tmp/i21-roundtrip.bin",2);}catch(...){threw=true;}assert(threw);i21::Reasons r;r.captured++;r.exclude(i21::Reason::CC);r.exclude(i21::Reason::MultiClass);r.exclude(i21::Reason::Cap);assert(r.captured==1&&r.cc==1&&r.multi_class==1&&r.cap==1);}
