#pragma once
#include <stdint.h>
namespace tx6 {
constexpr uint64_t protocol = 0x54583601;
constexpr uint32_t absent = 0xffffffffU;
constexpr uint32_t profile = 0x120075, limit = 0x120057;
constexpr uint32_t cpuRPM = 0x110013, gpuRPM = 0x110014;
constexpr uint32_t cpuTemp = 0x120094, gpuTemp = 0x120097;
constexpr uint32_t cpuFan = 0x110024, gpuFan = 0x110025;
constexpr uint32_t dsts = 0x53545344, devs = 0x53564544;
inline uint32_t parse(uint32_t r, uint32_t min, uint32_t max) {
    if (!(r & 0x10000) || r == 0xfffffffeU || r == absent) return absent;
    uint32_t n = r & 0xffff;
    return n >= min && n <= max ? n : absent;
}
// WMNB 的 0x10003 表示支持三种模式。只有 0 到 2 可作为风扇表索引。
constexpr uint32_t profileCapability=0x10003, profileNoRead=3;
inline uint32_t profileValue(uint32_t status,uint32_t ftbl) {
    if (status==profileCapability) return ftbl<=2 ? ftbl : profileNoRead;
    return parse(status,0,2);
}
inline bool profileAccepted(uint64_t requested,uint64_t result,uint64_t observed) {
    return requested<=2 && result==1 && (observed==requested || observed==profileNoRead);
}
inline bool ceiling(uint64_t x) { return x == 60 || x == 80 || x == 100; }
inline bool allowedMode(uint64_t m, bool ac) { return m <= 2 && (m != 1 || ac); }
inline unsigned fanIndex(unsigned mode) { return mode == 1 ? 2 : mode == 2 ? 1 : 0; }
struct Curve { uint8_t temp[8], duty[8]; };
static_assert(sizeof(Curve)==16,"WMI payload");
inline bool plausible(const Curve &c) {
    for(int i=0;i<8;i++)
        if (c.temp[i]<10 || c.temp[i]>110 || c.duty[i]>100 ||
            (i && (c.temp[i]<=c.temp[i-1] || c.duty[i]<c.duty[i-1]))) return false;
    return c.duty[7] >= 30;
}
// 自定义曲线沿用固件温度点，各点占空比下限由同一模式的原厂表确定。
inline bool validate(const Curve &c, const Curve &base) {
    if (!plausible(c) || !plausible(base)) return false;
    for(int i=0;i<8;i++)
        if(c.temp[i]!=base.temp[i] || c.duty[i]<base.duty[i]) return false;
    return true;
}
// 每个 WMI 描述符占 20 字节。匹配华硕管理接口的 GUID、对象名、实例和方法标志。
inline bool hasManagement(const uint8_t *bytes, unsigned length) {
    constexpr uint8_t signature[]={0xd0,0x5e,0x84,0x97,0x6d,0x4e,0xde,0x11,
        0x8a,0x39,0x08,0x00,0x20,0x0c,0x9a,0x66,'N','B'};
    if(!bytes || length>4096 || length%20) return false;
    for(unsigned off=0;off<length;off+=20) {
        unsigned j=0;
        while(j<sizeof(signature) && bytes[off+j]==signature[j]) ++j;
        if(j==sizeof(signature) && bytes[off+18] && bytes[off+19]==2) return true;
    }
    return false;
}
inline bool curveTarget(uint64_t requested, unsigned current, bool ac) {
    return ac && requested<=2 && (current==requested || current==profileNoRead);
}
inline unsigned mhz(uint64_t a,uint64_t m) {
    if (m<20000 || m>240000000 || a>600000000) return absent;
    uint64_t f=a*2400/m;
    return f>=200 && f<=5600 ? (uint32_t)f : absent;
}
}
