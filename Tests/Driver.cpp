#include "../Bridge/Policy.hpp"
#include <cassert>
#include <cstdio>
using namespace tx6;
int main(){
    assert(parse(absent,0,100)==absent && parse(0,0,2)==absent);
    assert(parse(0x10000,0,2)==0 && parse(0x10002,0,2)==2 && parse(0x10003,0,2)==absent);
    assert(parse(0x10000+55,0,120)==55);
    assert(profileValue(0x10003,absent)==profileNoRead);
    assert(profileValue(0x10003,42)==profileNoRead);
    assert(profileValue(0x10003,1)==1 && profileValue(0x10001,2)==1);
    assert(profileValue(0,1)==absent && profileValue(0xfffffffe,1)==absent);
    for(unsigned mode=0;mode<3;mode++) {
        assert(profileValue(0x10003,mode)==mode);
        assert(profileAccepted(mode,1,mode) && profileAccepted(mode,1,profileNoRead));
        assert(!profileAccepted(mode,1,(mode+1)%3));
        assert(!profileAccepted(mode,0,mode) && !profileAccepted(mode,1,absent));
    }
    assert(!profileAccepted(3,1,profileNoRead) && !allowedMode(profileNoRead,true));
    uint8_t wdg[]={0xd0,0x5e,0x84,0x97,0x6d,0x4e,0xde,0x11,0x8a,0x39,0x08,0x00,0x20,0x0c,0x9a,0x66,'N','B',1,2};
    assert(hasManagement(wdg,20) && !hasManagement(wdg,19) && !hasManagement(nullptr,20));
    wdg[19]=0;assert(!hasManagement(wdg,20));
    assert(curveTarget(0,3,true) && curveTarget(2,2,true));
    assert(!curveTarget(0,1,true) && !curveTarget(2,3,false) && !curveTarget(0,absent,true));
    assert(!curveTarget(UINT64_MAX,3,true));
    assert(fanIndex(1)==2 && fanIndex(2)==1);
    assert(mhz(5000000,2400000)==5000 && mhz(0,0)==absent && mhz(UINT64_MAX,70000)==absent);
    Curve orig={{30,50,59,69,76,80,90,100},{17,26,39,47,52,67,81,90}};
    assert(validate(orig,orig));
    for(unsigned i=0;i<256;i++){
        assert(allowedMode(i,false)==(i==0 || i==2));
        assert(allowedMode(i,true)==(i<3));
        assert(ceiling(i)==(i==60||i==80||i==100));
        for(int j=0;j<8;j++){
            Curve c=orig;
            c.temp[j]=i;
            assert(validate(c,orig)==(i==orig.temp[j]));
            c=orig;c.duty[j]=i;
            assert(validate(c,orig)==(i>=orig.duty[j] && i<=(j==7?100:orig.duty[j+1])));
        }
    }
    assert(!allowedMode(UINT64_MAX,true) && !ceiling(UINT64_MAX));
    puts("PASS: WMI range, firmware curve floors, response decoding, sample rejection");
}
