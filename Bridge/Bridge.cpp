#include <IOKit/IOLib.h>
#include <IOKit/IOUserClient.h>
#include <IOKit/acpi/IOACPIPlatformDevice.h>
#include <kern/task.h>
#include <kern/clock.h>
#include <pexpert/pexpert.h>
#include "Policy.hpp"
extern "C" int rdmsr_carefully(uint32_t, uint32_t *, uint32_t *);
extern "C" int cpu_number(void);
using namespace tx6;

namespace {
uint64_t nowNS() {
    uint64_t n; absolutetime_to_nanoseconds(mach_absolute_time(),&n); return n;
}
bool targetCPU() {
    uint32_t a=0,b,c,d;
    asm volatile("cpuid" : "+a"(a),"=b"(b),"=c"(c),"=d"(d));
    if (b!=0x68747541 || d!=0x69746e65 || c!=0x444d4163) return false;
    a=1; asm volatile("cpuid" : "+a"(a),"=b"(b),"=c"(c),"=d"(d));
    return (a&0x0fff0ff0U)==0x00a60f10U;
}
bool valueIs(IORegistryEntry *e,const char *key, uint32_t v) {
    OSObject *obj=e->copyProperty(key);
    auto x=OSDynamicCast(OSData,obj);
    bool ok=x && x->getLength()==4 && !memcmp(x->getBytesNoCopy(),&v,4);
    OSSafeReleaseNULL(obj); return ok;
}
bool board() {
    auto gpu=IORegistryEntry::fromPath("IOService:/AppleACPIPlatformExpert/PCI0@0/AppleACPIPCI/GPP0@1,1/IOPP/GFX0@0");
    if(!gpu) return false;
    bool ok=valueIs(gpu,"vendor-id",0x10de) && valueIs(gpu,"device-id",0x2d58)
        && valueIs(gpu,"subsystem-vendor-id",0x1043) && valueIs(gpu,"subsystem-id",0x3d48);
    gpu->release(); return ok;
}
bool onAC() {
    auto e=IORegistryEntry::fromPath("IOService:/AppleACPIPlatformExpert/ACAD");
    auto ac=OSDynamicCast(IOACPIPlatformDevice,e);
    UInt32 value=0;
    bool ok=ac && ac->evaluateInteger("_PSR",&value)==kIOReturnSuccess && value==1;
    OSSafeReleaseNULL(e); return ok;
}
bool counter(uint32_t msr,uint64_t &out) {
    uint32_t hi=0,lo=0;
    if (rdmsr_carefully(msr,&lo,&hi)) return false;
    out=(uint64_t(hi)<<32)|lo; return true;
}
unsigned clockSample() {
    // APERF 与 MPERF 属于逻辑核心，跨核样本不参与频率估算。
    for(unsigned j=0;j<3;j++) {
        uint64_t a,m,b,n; int cpu=cpu_number();
        if(!counter(0xe8,a)||!counter(0xe7,m)) return absent;
        if(cpu_number()!=cpu) continue;
        IOSleep(2);
        if(cpu_number()!=cpu) continue;
        if(!counter(0xe8,b)||!counter(0xe7,n)) return absent;
        if(cpu_number()==cpu && b>a && n>m) return mhz(b-a,n-m);
    }
    return absent;
}
struct Guard { IOLock *lock; explicit Guard(IOLock *p):lock(p){IOLockLock(lock);} ~Guard(){IOLockUnlock(lock);} };
}
class TX6Bridge final : public IOService {
    OSDeclareDefaultStructors(TX6Bridge)
    IOACPIPlatformDevice *atk=nullptr;
    IOLock *mutex=nullptr;
    uint64_t lastRead=0,lastWrite=0;
    bool ready=false,identified=false,localCounters=false;
    bool identify() {
        if(identified) return true;
        localCounters=targetCPU() && board();
        if(localCounters) {identified=true;return true;}
        OSObject *desc=nullptr;
        if(atk->evaluateObject("_WDG",&desc)==kIOReturnSuccess) {
            auto data=OSDynamicCast(OSData,desc);
            identified=data && hasManagement(static_cast<const uint8_t *>(data->getBytesNoCopy()),data->getLength());
        }
        OSSafeReleaseNULL(desc);
        return identified;
    }
    OSObject *call(uint32_t method,uint32_t dev,const void *payload) {
        uint32_t arg[6]={dev,0,0,0,0,0};
        memcpy(arg+1,payload,16);
        OSObject *args[]={OSNumber::withNumber(0ULL,32),OSNumber::withNumber((uint64_t)method,32),OSData::withBytes(arg,sizeof arg)};
        OSObject *answer=nullptr;
        if(args[0] && args[1] && args[2] && atk->evaluateObject("WMNB",&answer,args,3)!=kIOReturnSuccess)
            OSSafeReleaseNULL(answer);
        for(auto &p:args) OSSafeReleaseNULL(p);
        return answer;
    }
    uint32_t number(uint32_t method,uint32_t id,uint32_t value=0) {
        uint32_t arg[4]={value,0,0,0};
        OSObject *o=call(method,id,arg);
        auto n=OSDynamicCast(OSNumber,o); auto d=OSDynamicCast(OSData,o);
        uint32_t r=absent;
        if(n) r=n->unsigned32BitValue();
        else if(d && d->getLength()>=4) memcpy(&r,d->getBytesNoCopy(),4);
        OSSafeReleaseNULL(o); return r;
    }
    bool factory(unsigned id,unsigned mode,Curve &c) {
        uint32_t arg[4]={fanIndex(mode),0,0,0};
        auto obj=call(dsts,id,arg); auto d=OSDynamicCast(OSData,obj);
        bool ok=d && d->getLength()>=16;
        if(ok) memcpy(&c,d->getBytesNoCopy(),16);
        OSSafeReleaseNULL(obj); return ok && plausible(c);
    }
    bool sendCurve(unsigned id, const Curve &c) {
        OSObject *o=call(devs,id,&c);
        auto n=OSDynamicCast(OSNumber,o); auto d=OSDynamicCast(OSData,o);
        uint32_t result=absent;
        if(n) result=n->unsigned32BitValue();
        else if(d && d->getLength()>=4) memcpy(&result,d->getBytesNoCopy(),4);
        OSSafeReleaseNULL(o); return result==1;
    }
    unsigned mode() {
        const uint32_t status=number(dsts,profile);
        // FTBL 仅适用于已适配的嵌入式控制器布局。
        if(!localCounters) return profileValue(status,absent);
        UInt32 ftbl=absent;
        if(status==profileCapability &&
           atk->evaluateInteger("\\_SB_.PCI0.SBRG.EC0_.FTBL",&ftbl)!=kIOReturnSuccess)
            ftbl=absent;
        return profileValue(status,ftbl);
    }
    IOReturn setProfile(unsigned m, uint64_t *out) {
        if(!allowedMode(m,onAC()) || mode()==absent) return kIOReturnNotPermitted;
        out[0]=number(devs,profile,m);
        IOSleep(100); out[1]=mode();
        if(out[0]==1 && out[1]!=m && out[1]!=profileNoRead) { IOSleep(200);out[1]=mode(); }
        return profileAccepted(m,out[0],out[1]) ? kIOReturnSuccess : kIOReturnIOError;
    }
    IOReturn pairedCurves(const uint64_t *in,uint64_t *out) {
        const unsigned current=mode();
        if(!curveTarget(in[1],current,onAC())) return kIOReturnNotPermitted;
        const unsigned m=(unsigned)in[1];
        Curve cpu={},gpu={},cpuBase={},gpuBase={};
        memcpy(&cpu,in+2,sizeof cpu); memcpy(&gpu,in+4,sizeof gpu);
        if(!factory(cpuFan,m,cpuBase) || !factory(gpuFan,m,gpuBase)) return kIOReturnUnsupported;
        if(!validate(cpu,cpuBase) || !validate(gpu,gpuBase)) return kIOReturnBadArgument;

        // 仅支持模式设置的固件须在同一事务中选定目标模式。
        uint64_t result[2]={};
        if(current==profileNoRead && setProfile(m,result)!=kIOReturnSuccess) return kIOReturnIOError;
        if(!curveTarget(m,mode(),onAC())) return kIOReturnNotPermitted;

        // CPU 曲线可激活双风扇手动控制，先提交 GPU 表。中断时恢复固件调速。
        if(!sendCurve(gpuFan,gpu) || !onAC() || !sendCurve(cpuFan,cpu) ||
           !curveTarget(m,mode(),onAC())) {
            const unsigned restore=(m==1 && !onAC()) ? 0 : m;
            setProfile(restore,result);
            return kIOReturnIOError;
        }
        out[0]=1;out[1]=m;
        return kIOReturnSuccess;
    }
    void sample(uint64_t *o) {
        o[0]=protocol;
        o[1]=mode();
        o[2]=parse(number(dsts,limit),0,100);
        o[3]=parse(number(dsts,cpuRPM),0,120);
        o[4]=parse(number(dsts,gpuRPM),0,120);
        o[5]=parse(number(dsts,cpuTemp),1,115);
        o[6]=parse(number(dsts,gpuTemp),1,115);
        o[7]=onAC();
        uint64_t u=0,e=0;
        const bool energy=localCounters && counter(0xc0010299,u) && counter(0xc001029b,e);
        o[8]=energy ? ((u>>8)&31) : absent;
        o[9]=energy ? (uint32_t)e : absent;
        o[10]=nowNS(); o[11]=localCounters ? clockSample() : absent;
    }
public:
    bool start(IOService *p) override {
        auto dev=OSDynamicCast(IOACPIPlatformDevice,p);
        if(!dev || strcmp(p->getName(),"ATKD") || PE_parse_boot_argn("-tx6off",nullptr,0)) return false;
        if(dev->validateObject("WMNB")!=kIOReturnSuccess) {
            IOLog("TX6Bridge: ATKD.WMNB missing; disabled\n");return false;
        }
        mutex=IOLockAlloc();
        if(!mutex || !IOService::start(p)) return false;
        atk=dev; ready=true;
        setProperty("TX6Protocol",protocol,32);
        setProperty("TX6Revision",12U,32);
        IOLog("TX6Bridge: ATKD.WMNB ready, requests only\n");
        registerService(); return true;
    }
    void stop(IOService *p) override {
        { Guard g(mutex); ready=false; atk=nullptr; }
        IOService::stop(p);
    }
    void free() override { if(mutex) IOLockFree(mutex); IOService::free(); }
    IOReturn request(uint32_t op,const uint64_t *in,uint64_t *o) {
        Guard guard(mutex);
        if(!ready || isInactive()) return kIOReturnOffline;
        uint64_t now=nowNS();
        bool writing=op==1 || op==2 || op==4 || op==5;
        if((lastRead && now-lastRead<150000000ULL) || (writing && lastWrite && now-lastWrite<800000000ULL)) return kIOReturnBusy;
        if(!identify()) return kIOReturnUnsupported;
        lastRead=now;
        if(writing) lastWrite=now;
        if(op==0) {sample(o);return kIOReturnSuccess;}
        if(op==1) {
            if(in[1]>2) return kIOReturnBadArgument;
            return setProfile((unsigned)in[1],o);
        }
        if(op==5) return pairedCurves(in,o);
        if(op==2) {
            if(!ceiling(in[1]) || parse(number(dsts,limit),0,100)==absent) return kIOReturnNotPermitted;
            o[0]=number(devs,limit,(uint32_t)in[1]);
            IOSleep(100); o[1]=parse(number(dsts,limit),0,100);
            return o[0]==1 ? kIOReturnSuccess : kIOReturnIOError;
        }
        if(in[1]>2 || in[2]>1) return kIOReturnBadArgument;
        const unsigned m=(unsigned)in[1];
        if(op==4 && m!=mode()) return kIOReturnNotPermitted;
        unsigned id=in[2] ? gpuFan : cpuFan;
        Curve base={};
        if(!factory(id,m,base)) return kIOReturnUnsupported;
        if(op==3) { memcpy(o,&base,sizeof base); return kIOReturnSuccess; }
        if(op==4) {
            Curve c={}; memcpy(&c,in+3,sizeof c);
            if(!validate(c,base) || !onAC() || mode()!=m) return kIOReturnNotPermitted;
            o[0]=sendCurve(id,c); o[1]=mode();
            return o[0] && o[1]==m ? kIOReturnSuccess : kIOReturnIOError;
        }
        return kIOReturnUnsupported;
    }
};
OSDefineMetaClassAndStructors(TX6Bridge,IOService)
class TX6Client final : public IOUserClient {
    OSDeclareDefaultStructors(TX6Client)
public:
    IOReturn clientClose() override { if(!isInactive()) terminate(); return kIOReturnSuccess; }
    IOReturn externalMethod(uint32_t op,IOExternalMethodArguments *a,IOExternalMethodDispatch *,OSObject *,void *) override {
        const uint8_t nIn[]={1,2,2,3,5,6},nOut[]={12,2,2,2,2,2};
        if(op>5 || !a || a->asyncWakePort || a->structureInputSize || a->structureOutputSize ||
            a->structureInputDescriptor || a->structureOutputDescriptor || !a->scalarInput || !a->scalarOutput ||
            a->scalarInputCount!=nIn[op] || a->scalarOutputCount!=nOut[op] || a->scalarInput[0]!=protocol)
            return kIOReturnBadArgument;
        if (clientHasPrivilege(current_task(),"console")!=kIOReturnSuccess) return kIOReturnNotPrivileged;
        auto b=OSDynamicCast(TX6Bridge,getProvider());
        if(!b || isInactive()) return kIOReturnOffline;
        bzero(a->scalarOutput,sizeof(uint64_t)*nOut[op]);
        return b->request(op,a->scalarInput,a->scalarOutput);
    }
};
OSDefineMetaClassAndStructors(TX6Client,IOUserClient)
