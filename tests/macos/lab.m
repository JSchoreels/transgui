#import <AppKit/AppKit.h>
#import <mach/mach.h>
#import <malloc/malloc.h>
#include <stdio.h>
#include <stdlib.h>
#include <time.h>
#include <unistd.h>

extern void StartObserver(void *);
extern void StopObserver(void);
enum { Limit = 166195, SampleSize = 4096, PulseCount = 64 };
static __weak NSEvent **events;
static __weak NSEvent *returned[SampleSize];
static unsigned produced, observed, overflow;
static BOOL tracking, native, ended, signalled, loopReturned, pumpResumed;
static unsigned begins, ends, cancels, failures, sent, received, fallbacks;
static uint64_t startTime, basePhys;
static size_t baseHeap;
static const short TestSubtype = 1731;
static const NSInteger LabMarker = 0x53125;

static void check(BOOL condition, const char *description) {
    if (!condition) {
        fprintf(stderr, "FAIL %s\n",description);
        failures++;
    }
}
static uint64_t now(void) { return clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW); }
static unsigned live(__weak NSEvent **refs, unsigned count) {
    unsigned result=0;
    for (unsigned j=0;j<count;j+=256) @autoreleasepool {
        for (unsigned i=j;i<count && i<j+256;i++) if (refs[i]!=nil) result++;
    }
    return result;
}
static void snapshot(const char *phase) {
    task_vm_info_data_t vm={0};
    mach_msg_type_number_t count=TASK_VM_INFO_COUNT;
    if(task_info(mach_task_self(),TASK_VM_INFO,(task_info_t)&vm,&count)!=KERN_SUCCESS) exit(4);
    malloc_statistics_t stats={0};
    malloc_zone_statistics(NULL,&stats);
    if(!basePhys) {baseHeap=stats.size_in_use; basePhys=vm.phys_footprint;}
    printf("%8.2f ms %-20s made=%u live=%u delivered=%u observed=%u observedLive=%u heapKiB=%.0f footprintKiB=%.0f\n",
           (now()-startTime)/1e6,phase,produced,live(events,produced),received,
           observed,live(returned,observed),((double)stats.size_in_use-baseHeap)/1024,
           ((double)vm.phys_footprint-basePhys)/1024);
    fflush(stdout);
}
static NSEvent *makeEvent(void) {
    NSEvent *e=[NSEvent otherEventWithType:NSEventTypeApplicationDefined location:NSZeroPoint
                       modifierFlags:0 timestamp:([NSProcessInfo processInfo].systemUptime) windowNumber:0 context:nil subtype:TestSubtype
                       data1:LabMarker data2:produced];
    if(!e || produced>=Limit) exit(3);
    events[produced++]=e;
    return e;
}
static BOOL isPulse(NSEvent *e) {
    return e && e.type==NSEventTypeApplicationDefined && e.subtype==TestSubtype && e.data1==LabMarker;
}

// Observe weakly. No input data or window names are recorded.
@interface LabApplication : NSApplication
@end
@implementation LabApplication
- (NSEvent *)nextEventMatchingMask:(NSEventMask)mask untilDate:(NSDate *)date
                           inMode:(NSRunLoopMode)mode dequeue:(BOOL)dequeue {
    NSEvent *e=[super nextEventMatchingMask:mask untilDate:date inMode:mode dequeue:dequeue];
    if (tracking && dequeue && e) {
        if (observed<SampleSize) returned[observed++]=e; else overflow++;
        if (isPulse(e)) received++;
    }
    return e;
}
@end

// Supply the root identity without detaching the system menu or deactivating the desktop.
@interface LabHost : NSObject
@property(assign) NSMenu *mainMenu;
@end
@implementation LabHost
@end
static LabHost *host;
static void post(NSString *name,id sender) {
    [[NSNotificationCenter defaultCenter] postNotificationName:name object:sender];
}
static void resignHost(void) {
    signalled=YES;
    snapshot("resign_proxy");
    post(NSApplicationWillResignActiveNotification,host);
}
static void recordCancel(void) {
    cancels++;
    check(signalled && tracking && !loopReturned,"cancel during tracking");
    snapshot("cancel_requested");
}

@interface RealMenu : NSMenu
@end
@implementation RealMenu
- (void)cancelTracking {
    recordCancel();
    [super cancelTracking];
}
@end

@interface MockMenu : NSObject
@property BOOL silent;
@property BOOL delayed;
@end
@implementation MockMenu
- (void)cancelTracking {
    recordCancel();
    if (!self.silent && !self.delayed) post(NSMenuDidEndTrackingNotification,self);
}
@end

@interface Monitor : NSObject
- (void)begin:(NSNotification *)note;
- (void)end:(NSNotification *)note;
- (void)pulse:(NSTimer *)timer;
- (void)resign:(NSTimer *)timer;
- (void)fallback:(NSTimer *)timer;
@end
@implementation Monitor
- (void)begin:(NSNotification *)note {
    if(note.object!=host.mainMenu) return;
    begins++;
    tracking=YES;
    snapshot("begin");
}
- (void)end:(NSNotification *)note {
    if(note.object!=host.mainMenu) return;
    ends++;
    ended=YES;
    tracking=NO;
    snapshot("end_notification");
}
- (void)pulse:(NSTimer *)timer {
    if(!tracking || signalled) return;
    // Private application queue only, never CGEventPost or a hardware event.
    @autoreleasepool {
        for(int i=0;i<4 && sent<PulseCount;i++) {
            [NSApp postEvent:makeEvent() atStart:NO];
            sent++;
        }
    }
    if(sent==PulseCount) [timer invalidate];
}
- (void)resign:(NSTimer *)timer {
    (void)timer;
    if(!loopReturned) resignHost();
}
- (void)fallback:(NSTimer *)timer {
    (void)timer;
    fallbacks++;
    [host.mainMenu cancelTrackingWithoutAnimation];
}
@end
static Monitor *monitor;
static NSTimer *schedule(SEL action,double seconds,BOOL repeating) {
    NSTimer *timer=[NSTimer timerWithTimeInterval:seconds target:monitor selector:action
                                        userInfo:nil repeats:repeating];
    NSRunLoop *run=[NSRunLoop currentRunLoop];
    [run addTimer:timer forMode:NSEventTrackingRunLoopMode];
    [run addTimer:timer forMode:NSDefaultRunLoopMode];
    [run addTimer:timer forMode:NSModalPanelRunLoopMode];
    return timer;
}
static void runNative(void) {
    RealMenu *menu=(RealMenu *)host.mainMenu;
    NSTimer *pulse=schedule(@selector(pulse:),.012,YES);
    NSTimer *signal=schedule(@selector(resign:),.40,NO);
    NSTimer *backup=schedule(@selector(fallback:),.85,NO);
    NSRect frame=NSScreen.mainScreen.visibleFrame;
    [menu popUpMenuPositioningItem:nil atLocation:NSMakePoint(NSMidX(frame)-100,NSMaxY(frame)-60) inView:nil];
    loopReturned=YES;
    [pulse invalidate];
    [signal invalidate];
    [backup invalidate];
    snapshot("popup_returned");
    check(ends==1 && begins==1 && ended && cancels==1 && !fallbacks,"native begin/cancel/end/return");
    check(sent>0,"synthetic pulses posted");
    check(!overflow,"weak observer capacity");
}
enum ModelCase { OuterPool, LocalPools, RetainedQueue, MissingEnd, DelayedEnd, CaseCount };
static enum ModelCase scenario;
static NSMutableArray *held;
static void runModel(void) {
    MockMenu *m=(MockMenu *)host.mainMenu;
    m.silent=scenario==MissingEnd;
    m.delayed=scenario==DelayedEnd;
    post(NSMenuDidBeginTrackingNotification,m);
    for(unsigned i=0;i<Limit;i++) {
        if(scenario==OuterPool) makeEvent();
        else @autoreleasepool {
            NSEvent *e=makeEvent();
            if(scenario==RetainedQueue) [held addObject:e];
        }
    }
    unsigned expected=scenario==OuterPool || scenario==RetainedQueue ? Limit:0;
    check(live(events,produced)==expected,"live before cancellation");
    resignHost();
    post(NSApplicationWillResignActiveNotification,host);
    check(cancels==1,"one cancellation despite duplicate resign");
    if(m.delayed) {
        check(!ended,"await asynchronous end");
        post(NSMenuDidEndTrackingNotification,m);
    }
    if(m.silent) {
        check(!ended && !loopReturned,"silence must not count as completion");
        snapshot("missing_end_detected");
    } else {
        check(ended && ends==1,"end delivered");
        check(!loopReturned,"notification alone is not loop return");
    }
    // A modeled loop may return without an end notification.
    loopReturned=YES;
    snapshot("model_returned");
    check(live(events,produced)==expected,"live before pool drain");
}
static void drive(void *unused) {
    (void)unused;
    @autoreleasepool {
        snapshot("before");
        if(native) runNative(); else runModel();
    }
    snapshot("after_outer_drain");
    if(!native) check(live(events,produced)==(scenario==RetainedQueue?Limit:0),"post-drain retention");
}
static void resumed(void *unused) {
    (void)unused;
    pumpResumed=YES;
    snapshot("default_resumed");
}
static void runSource(void (*perform)(void *)) {
    CFRunLoopSourceContext ctx={.perform=perform};
    CFRunLoopSourceRef src=CFRunLoopSourceCreate(NULL,0,&ctx);
    CFRunLoopAddSource(CFRunLoopGetCurrent(),src,kCFRunLoopDefaultMode);
    CFRunLoopSourceSignal(src);
    uint64_t deadline=now()+1000000000;
    do {
        CFRunLoopRunInMode(kCFRunLoopDefaultMode,.05,true);
    } while(!(perform==drive?loopReturned:pumpResumed) && now()<deadline);
    CFRunLoopSourceInvalidate(src);
    CFRelease(src);
}
static void checkQueue(void) {
    unsigned pending=0;
    @autoreleasepool {
        for(unsigned i=0;i<PulseCount+16;i++) {
            NSEvent *e=[NSApp nextEventMatchingMask:NSEventMaskApplicationDefined
                                          untilDate:[NSDate distantPast] inMode:NSDefaultRunLoopMode dequeue:YES];
            if(!e) break;
            if(isPulse(e)) pending++;
        }
    }
    printf("pendingInAppQueue=%u\n",pending);
    snapshot("after_queue_probe");
    CFRunLoopRunInMode(kCFRunLoopDefaultMode,.12,false);
    snapshot("after_120ms");
}
static void runCase(void) {
    tracking=ended=signalled=loopReturned=pumpResumed=NO;
    begins=ends=cancels=produced=0;
    basePhys=0;
    startTime=now();
    if(!native) printf("scenario=%u\n",scenario);
    StartObserver(host);
    runSource(drive);
    check(loopReturned,"driver returned from tracking");
    if(native) snapshot("source_returned");
    runSource(resumed);
    check(pumpResumed,"default mode resumed");
    if(!native) {
        check(ended==(scenario!=MissingEnd),"end and return independently verified");
        [held removeAllObjects];
        check(live(events,produced)==0,"all synthetic objects released");
        snapshot("queue_cleared");
    } else {
        checkQueue();
        printf("sent=%u receivedInNextEvent=%u fallback=%u overflow=%u\n",sent,received,fallbacks,overflow);
    }
    StopObserver();
}
int RunLab(int visible) {
    native=visible!=0;
    alarm(native ? 4 : 30);
    @autoreleasepool {
        events=calloc(Limit,sizeof(*events));
        if(!events) return 2;
        host=[[LabHost alloc] init];
        monitor=[[Monitor alloc] init];
        NSNotificationCenter *center=[NSNotificationCenter defaultCenter];
        [center addObserver:monitor selector:@selector(begin:) name:NSMenuDidBeginTrackingNotification object:nil];
        [center addObserver:monitor selector:@selector(end:) name:NSMenuDidEndTrackingNotification object:nil];
        if(native) {
            [LabApplication sharedApplication];
            [NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory];
            [NSApp finishLaunching];
            RealMenu *menu=[[RealMenu alloc] initWithTitle:@"MenuLab"];
            [menu addItemWithTitle:@"Test Cocoa · fermeture automatique" action:NULL keyEquivalent:@""];
            host.mainMenu=menu;
            runCase();
            [menu release];
        } else {
            held=[[NSMutableArray alloc]init];
            host.mainMenu=(NSMenu *)[[MockMenu alloc]init];
            for(scenario=OuterPool;scenario<CaseCount;scenario++) @autoreleasepool { runCase(); }
            [host.mainMenu release];
            [held release];
            check(NSApp==nil,"no NSApplication in headless mode");
        }
        [center removeObserver:monitor];
        [monitor release];
        [host release];
        for(unsigned i=0;i<produced;i++) events[i]=nil;
        free(events);
    }
    alarm(0);
    printf("%s failures=%u\n",failures?"FAIL":"PASS",failures);
    return failures?1:0;
}
