#pragma once
#include <cstdint>
#include <fstream>
#include <stdexcept>
#include <string>
#include <vector>
#include <limits>
namespace i21 {
static constexpr uint32_t version=1; static constexpr uint64_t default_cap=512ull*1024*1024;
struct Header { char magic[8]; uint32_t version,reserved; uint64_t payload_bytes; };
inline void write(const std::string& path,const std::vector<uint8_t>& payload,uint64_t cap=default_cap) { if(payload.size()>cap) throw std::runtime_error("I21 capture byte cap exceeded"); Header h{{'R','L','I','O','N','I','2','1'},version,0,(uint64_t)payload.size()}; std::ofstream f(path,std::ios::binary|std::ios::trunc); if(!f) throw std::runtime_error("cannot open capture"); f.write((const char*)&h,sizeof h); f.write((const char*)payload.data(),payload.size()); if(!f) throw std::runtime_error("capture write failed"); }
inline std::vector<uint8_t> read(const std::string& path,uint64_t cap=default_cap) { std::ifstream f(path,std::ios::binary); Header h{}; if(!f.read((char*)&h,sizeof h)) throw std::runtime_error("truncated header"); if(std::string(h.magic,8)!="RLIONI21"||h.version!=version||h.payload_bytes>cap||h.payload_bytes>std::numeric_limits<size_t>::max()) throw std::runtime_error("invalid/capped capture"); std::vector<uint8_t>b((size_t)h.payload_bytes); if(!b.empty()&&!f.read((char*)b.data(),b.size())) throw std::runtime_error("truncated payload"); if(f.peek()!=EOF) throw std::runtime_error("trailing bytes"); return b; }
enum class Reason { Unsupported, CC, MultiImage, MultiClass, Cap };
struct Reasons { uint64_t captured=0,unsupported=0,cc=0,multi_image=0,multi_class=0,cap=0;
 void exclude(Reason r){switch(r){case Reason::Unsupported:++unsupported;break;case Reason::CC:++cc;break;case Reason::MultiImage:++multi_image;break;case Reason::MultiClass:++multi_class;break;case Reason::Cap:++cap;break;}}
};
}
