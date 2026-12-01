#import "PadSensor.h"
#import <Foundation/Foundation.h>
#import <dlfcn.h>
#import <stdatomic.h>
#import <objc/message.h>

typedef struct { float x,y; } ODPoint;
typedef struct { ODPoint position, velocity; } Vector;
typedef struct {
    int frame; double time; int ident, state, finger, hand; Vector normal;
    float size; int reserved; float angle, major, minor; Vector absolute;
    int reserved2[2]; float density;
} Contact;
typedef int (*FrameFn)(void *,Contact *,int,double,int);

static CFArrayRef devices;
static void (*startDevice)(void *,int), (*stopDevice)(void *);
static void (*registerFrame)(void *,FrameFn), (*unregisterFrame)(void *,FrameFn);
static _Atomic(ODTouchFrame) recipient;
static atomic_bool wholePad;
static _Atomic(uintptr_t) owner;

static int frame(void *device, Contact *data, int count, double time, int sequence) {
    ODTouchFrame send = atomic_load(&recipient);
    if (!send) return 0;
    Contact *first = NULL, *second = NULL;
    for (int i=0;i<count;i++) {
        if (data[i].state != 3 && data[i].state != 4) continue;
        if (!first) first = &data[i];
        else if (!second) second = &data[i];
        else { second = NULL; first = NULL; break; }
    }
    uintptr_t key = (uintptr_t)device, current = atomic_load(&owner);
    if (current && current != key) return 0;
    if (!first) {
        if (current == key) { atomic_store(&owner,0); send(key,0,0,0,0,0,0); }
        return 0;
    }
    ODPoint p = first->normal.position, q = second ? second->normal.position : (ODPoint){0,0};
    if (!current && !atomic_load(&wholePad) && p.x > .10 && p.x < .90 && (!second || (q.x > .10 && q.x < .90))) return 0;
    if (!current && !atomic_compare_exchange_strong(&owner,&current,key)) return 0;
    send(key,second ? 2 : 1, first->ident,p.x,p.y,q.x,q.y);
    return 0;
}

bool ODStartPad(ODTouchFrame callback) {
    if (devices) return true;
    static void *handle;
    if (!handle) handle=dlopen("/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport", RTLD_LAZY);
    if (!handle) return false;
    CFArrayRef (*list)(void) = dlsym(handle,"MTDeviceCreateList");
    startDevice=dlsym(handle,"MTDeviceStart"); stopDevice=dlsym(handle,"MTDeviceStop");
    registerFrame=dlsym(handle,"MTRegisterContactFrameCallback"); unregisterFrame=dlsym(handle,"MTUnregisterContactFrameCallback");
    if (!list || !startDevice || !stopDevice || !registerFrame || !unregisterFrame) return false;
    devices=list();
    if (!devices || CFArrayGetCount(devices)==0) { if (devices) CFRelease(devices); devices=NULL; return false; }
    atomic_store(&recipient,callback);
    for (id value in (__bridge NSArray *)devices) {
        void *device=(__bridge void *)value; registerFrame(device,frame); startDevice(device,0);
    }
    return true;
}
void ODWatchWholePad(bool enabled) { atomic_store(&wholePad,enabled); }
void ODStopPad(void) {
    atomic_store(&recipient,NULL);
    if (!devices) return;
    for (id value in (__bridge NSArray *)devices) {
        void *device=(__bridge void *)value; unregisterFrame(device,frame); stopDevice(device);
    }
    CFRelease(devices); devices=NULL; atomic_store(&owner,0);
}

@protocol ODLightClient
- (BOOL)getStrength:(float *)strength;
- (BOOL)setStrength:(float)value commit:(BOOL)commit;
- (BOOL)getBlueLightStatus:(void *)status;
- (BOOL)setEnabled:(BOOL)enabled;
- (BOOL)enabled;
- (NSArray<NSNumber *> *)copyKeyboardBacklightIDs;
- (float)brightnessForKeyboard:(uint64_t)keyboard;
- (BOOL)setBrightness:(float)value forKeyboard:(uint64_t)keyboard;
@end

float ODDisplayControl(int control, bool write, float value) {
    static NSArray *clients;
    static dispatch_once_t once;
    dispatch_once(&once,^{
        dlopen("/System/Library/PrivateFrameworks/CoreBrightness.framework/CoreBrightness",RTLD_LAZY);
        clients = [@[[NSClassFromString(@"CBBlueLightClient") new] ?: NSNull.null,
                     [NSClassFromString(@"CBTrueToneClient") new] ?: NSNull.null,
                     [NSClassFromString(@"KeyboardBrightnessClient") new] ?: NSNull.null] copy];
    });
    @try {
        id<ODLightClient,NSObject> client=clients[control < 2 ? 0 : control == 2 ? 1 : 2];
        if (control==0 && [client respondsToSelector:@selector(getStrength:)] && [client respondsToSelector:@selector(setStrength:commit:)]) {
            float out=0; if (write) return [client setStrength:value commit:YES] ? value : -1;
            return [client getStrength:&out] ? out : -1;
        }
        if (control==1 && [client respondsToSelector:@selector(getBlueLightStatus:)] && [client respondsToSelector:@selector(setEnabled:)]) {
            uint64_t storage[32]={0}; if (write) return [client setEnabled:value>.5] ? value : -1;
            return [client getBlueLightStatus:storage] ? ((unsigned char *)storage)[1] : -1;
        }
        if (control==2 && [client respondsToSelector:@selector(enabled)] && [client respondsToSelector:@selector(setEnabled:)]) {
            if (write) return [client setEnabled:value>.5] ? value : -1;
            return [client enabled];
        }
        if (control==3 && [client respondsToSelector:@selector(copyKeyboardBacklightIDs)] && [client respondsToSelector:@selector(brightnessForKeyboard:)] && [client respondsToSelector:@selector(setBrightness:forKeyboard:)]) {
            NSArray *ids=[client copyKeyboardBacklightIDs];
            NSNumber *number=ids.firstObject; uint64_t k=number.unsignedLongLongValue;
            if (!number) return -1;
            if (write) return [client setBrightness:value forKeyboard:k] ? value : -1;
            return [client brightnessForKeyboard:k];
        }
    } @catch (NSException *exception) { return -1; }
    return -1;
}
