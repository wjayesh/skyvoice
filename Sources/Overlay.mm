#import <ScreenCaptureKit/ScreenCaptureKit.h>
#import "Recognition.h"
#import "Playback.mm"
#include "Bubble.hpp"
#include "Panel.hpp"
#include <vector>

static bool available() {
    NSDictionary *s=CFBridgingRelease(CGSessionCopyCurrentDictionary());
    return [s[(__bridge NSString *)kCGSessionOnConsoleKey] boolValue] && ![s[@"CGSSessionScreenIsLocked"] boolValue];
}
static AudioDeviceID outputDevice() {
    AudioObjectPropertyAddress a={kAudioHardwarePropertyDefaultOutputDevice,kAudioObjectPropertyScopeGlobal,0};
    AudioDeviceID d=0; UInt32 size=sizeof(d);
    return AudioObjectGetPropertyData(kAudioObjectSystemObject,&a,0,nullptr,&size,&d)==noErr ? d : 0;
}

struct FrameDiag {
    size_t winW = 0, winH = 0, scale = 1;
    bool isolated = false, empty = false;
    Panel panel{};
    PanelDiag panelDiag{};
    OcrDiag ocrDiag{};
    const char *ocrReject = nullptr;
};

static NSString *formatFrameDiag(const FrameDiag &d, const char *action) {
    if (!d.isolated) {
        double rfill = (d.panelDiag.rejectW && d.panelDiag.rejectH)
            ? (double)d.panelDiag.rejectPixels / (double)(d.panelDiag.rejectW * d.panelDiag.rejectH) : 0.0;
        return [NSString stringWithFormat:@"win=%zux%zu@%zux iso=0 reason=%s comps=%zu deco=%zu glyphs=%zu panels=%zu rej=%zux%zu(%.2f) action=%s",
                d.winW, d.winH, d.scale, panelRejectName(d.panelDiag.reject),
                d.panelDiag.components, d.panelDiag.decorations, d.panelDiag.glyphs, d.panelDiag.panels,
                d.panelDiag.rejectW, d.panelDiag.rejectH, rfill, action];
    }
    if (d.empty) {
        return [NSString stringWithFormat:@"win=%zux%zu@%zux iso=1 empty=1 deco=%zu action=%s",
                d.winW, d.winH, d.scale, d.panelDiag.decorations, action];
    }
    return [NSString stringWithFormat:@"win=%zux%zu@%zux iso=1 mode=%s box=%zux%zu(%.2f) deco=%zu glyphs=%zu ocr=%s@%zux lines=%zu drop=%zu minC=%.2f chars=%zu action=%s",
            d.winW, d.winH, d.scale, d.panelDiag.isTextBlock ? "text" : "panel",
            d.panel.width(), d.panel.height(), d.panel.fill(),
            d.panelDiag.decorations, d.panelDiag.glyphs, d.ocrReject ? d.ocrReject : "ok",
            d.ocrDiag.scale, d.ocrDiag.lines, d.ocrDiag.droppedLines,
            d.ocrDiag.minConf, d.ocrDiag.chars, action];
}

// Only an isolated, mostly filled rectangle on a transparent surface qualifies.
// Never send the full overlay or the pixels behind it to Vision.
static NSString *readBubble(CVPixelBufferRef buffer, BOOL &empty, size_t scale = 0, FrameDiag *diag = nullptr) {
    if (diag) *diag = {};
    if(CVPixelBufferGetPixelFormatType(buffer)!=kCVPixelFormatType_32BGRA ||
       CVPixelBufferLockBaseAddress(buffer,kCVPixelBufferLock_ReadOnly)!=kCVReturnSuccess) return nil;
    size_t w=CVPixelBufferGetWidth(buffer),h=CVPixelBufferGetHeight(buffer);
    size_t stride=CVPixelBufferGetBytesPerRow(buffer);
    auto base=(const uint8_t *)CVPixelBufferGetBaseAddress(buffer);
    Panel panel{};
    PanelDiag pdiag{};
    bool isolated=isolatePanel(base,w,h,stride,panel,scale,&pdiag);
    empty=isolated && !panel.pixels;
    if (diag) {
        diag->winW = w; diag->winH = h; diag->scale = scale ? scale : 1;
        diag->isolated = isolated; diag->empty = empty;
        diag->panel = panel; diag->panelDiag = pdiag;
    }
    if(!isolated || empty){
        CVPixelBufferUnlockBaseAddress(buffer,kCVPixelBufferLock_ReadOnly);return nil;
    }
    size_t width=panel.width(),height=panel.height(),x0=panel.left,y0=panel.top;
    std::vector<uint8_t> data(width*height*4);
    for(size_t y=0;y<height;y++) memcpy(data.data()+y*width*4,base+(y+y0)*stride+x0*4,width*4);
    CVPixelBufferUnlockBaseAddress(buffer,kCVPixelBufferLock_ReadOnly);
    CGColorSpaceRef rgb=CGColorSpaceCreateDeviceRGB();
    CGContextRef ctx=CGBitmapContextCreate(data.data(),width,height,8,width*4,rgb,kCGImageAlphaPremultipliedFirst|kCGBitmapByteOrder32Little);
    CGColorSpaceRelease(rgb);
    if(!ctx){ if (diag) diag->ocrReject = "ctx_fail"; return nil; }
    CGImageRef image=CGBitmapContextCreateImage(ctx);
    CGContextRelease(ctx);
    if(!image){ if (diag) diag->ocrReject = "img_fail"; return nil; }
    OcrDiag odiag{};
    NSString *answer=recognizeReply(image,&odiag);
    CGImageRelease(image);
    if (diag) diag->ocrDiag = odiag;
    if(!answer.length){ if (diag) diag->ocrReject = "no_text"; return nil; }
    if([answer rangeOfString:@"\\bhey[ ,]+sky(dive)?\\b" options:NSRegularExpressionSearch|NSCaseInsensitiveSearch].location!=NSNotFound){
        if (diag) diag->ocrReject = "wake_phrase";
        return nil;
    }
    return answer;
}
@interface Feed : NSObject {
@public
    SCStream *stream;
    id<SCStreamOutput> tap;
    size_t scale;
    BOOL lastBlank;
    Bubble bubble;
    NSNumber *baseline;
    NSTimer *settle;
}
@end
@implementation Feed
@end

@interface Overlay : NSObject<NSApplicationDelegate,SCStreamOutput,SCStreamDelegate,NSMenuDelegate>
-(void)observe:(NSString*)text empty:(BOOL)empty window:(NSNumber*)key;
-(void)observe:(NSString*)text empty:(BOOL)empty window:(NSNumber*)key diag:(const FrameDiag*)diag;
@end

@interface StreamTap : NSObject<SCStreamOutput> {
@public
    __weak Overlay *owner;
    NSNumber *windowKey;
    size_t scale;
}
@end
@implementation StreamTap
-(void)stream:(SCStream*)s didOutputSampleBuffer:(CMSampleBufferRef)sample ofType:(SCStreamOutputType)type {
    @autoreleasepool {
        if(type!=SCStreamOutputTypeScreen||!CMSampleBufferIsValid(sample))return;
        NSArray *a=(__bridge NSArray*)CMSampleBufferGetSampleAttachmentsArray(sample,false);
        NSNumber *state=[a.firstObject objectForKey:SCStreamFrameInfoStatus];
        if(!state||state.integerValue!=SCFrameStatusComplete)return;
        CVPixelBufferRef b=CMSampleBufferGetImageBuffer(sample);
        if(!b)return;
        BOOL blank=NO;
        FrameDiag d{};
        NSString *text=readBubble(b,blank,scale,&d);
        Overlay *app=owner;
        NSNumber *key=windowKey;
        if(!app)return;
        dispatch_async(dispatch_get_main_queue(),^{
            [app observe:text empty:blank window:key diag:&d];
        });
    }
}
@end

@implementation Overlay {
    NSStatusItem *icon;
    NSMutableDictionary<NSNumber *,Feed *> *feeds;
    NSMutableDictionary<NSNumber *,NSNumber *> *detachedWindows;
    NSRunningApplication *owner;
    Playback *voice;
    dispatch_queue_t frames;
    BOOL enabled, connecting, scanned, busy;
    NSUInteger generation, replies;
    NSString *status;
    NSString *lastSkipDiag;
    NSString *lastLoggedDiag;
    AudioDeviceID device;
    NSNumber *lastWindow;
    NSString *lastAnswer;
    double lastStart;
}
-(void)state:(NSString*)s {
    if([status isEqual:s])return;
    status=s;
    icon.button.toolTip=[@"Skyvoice · " stringByAppendingString:s];
    NSString *symbol = enabled ? @"speaker.wave.2.fill" : @"speaker.slash.fill";
    NSImage *image = [NSImage imageWithSystemSymbolName:symbol accessibilityDescription:@"Skyvoice"];
    [image setTemplate:YES];
    icon.button.image = image;
    [icon.button setAccessibilityLabel:icon.button.toolTip];
    if(getenv("SKYVOICE_STATUS"))fprintf(stderr,"%s\n",s.UTF8String);
}
-(void)applicationDidFinishLaunching:(NSNotification*)note {
    feeds=[NSMutableDictionary new];
    frames=dispatch_queue_create("skyvoice.frames",DISPATCH_QUEUE_SERIAL);
    icon=[NSStatusBar.systemStatusBar statusItemWithLength:NSSquareStatusItemLength];
    icon.button.imagePosition = NSImageOnly;
    icon.menu=[NSMenu new];icon.menu.delegate=self;
    voice=[Playback new];
    __weak Overlay *weakSelf=self;
    voice.safe=^BOOL{
        Overlay *app=weakSelf;
        return app && app->enabled && app->owner && !app->owner.terminated && available() &&
            app->device && app->device==outputDevice() && CGPreflightScreenCaptureAccess();
    };
    voice.status=^(NSString *s){[weakSelf playbackChanged:s];};
    [NSDistributedNotificationCenter.defaultCenter addObserver:self selector:@selector(reset:) name:@"com.apple.screenIsLocked" object:nil];
    for(NSString *n in @[NSWorkspaceWillSleepNotification,NSWorkspaceSessionDidResignActiveNotification])
        [NSWorkspace.sharedWorkspace.notificationCenter addObserver:self selector:@selector(reset:) name:n object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(refreshDisplays:) name:NSApplicationDidChangeScreenParametersNotification object:nil];
    AudioObjectPropertyAddress address={kAudioHardwarePropertyDefaultOutputDevice,kAudioObjectPropertyScopeGlobal,0};
    AudioObjectAddPropertyListenerBlock(kAudioObjectSystemObject,&address,dispatch_get_main_queue(),^(UInt32,const AudioObjectPropertyAddress *){[weakSelf audioDeviceChanged];});
    // macOS relaunch after a permission grant can drop command-line flags.
    NSUserDefaults *prefs=NSUserDefaults.standardUserDefaults;
    enabled=[NSProcessInfo.processInfo.arguments containsObject:@"--enable"] ||
        [prefs boolForKey:@"ResumeAfterPermission"];
    [prefs removeObjectForKey:@"ResumeAfterPermission"];
    [self state:enabled?@"Connecting":@"Paused"];
    if(enabled&&!CGPreflightScreenCaptureAccess()){
        [NSUserDefaults.standardUserDefaults setBool:YES forKey:@"ResumeAfterPermission"];
        CGRequestScreenCaptureAccess();
    }
    [self refresh];
    [NSTimer scheduledTimerWithTimeInterval:.8 repeats:YES block:^(NSTimer *timer){[weakSelf refresh];}];
}
-(void)menuNeedsUpdate:(NSMenu*)menu {
    [menu removeAllItems];
    [menu addItemWithTitle:status action:NULL keyEquivalent:@""];
    [menu addItemWithTitle:[NSString stringWithFormat:@"Connected overlays: %lu",(unsigned long)feeds.count] action:NULL keyEquivalent:@""];
    [menu addItemWithTitle:[NSString stringWithFormat:@"%lu replies this session",(unsigned long)replies] action:NULL keyEquivalent:@""];
    if(lastSkipDiag.length)
        [menu addItemWithTitle:[@"Last skip: " stringByAppendingString:lastSkipDiag] action:NULL keyEquivalent:@""];
    [menu addItem:NSMenuItem.separatorItem];
    [menu addItemWithTitle:enabled?@"Pause reading":@"Enable reading" action:@selector(toggle:) keyEquivalent:@""].target=self;
    [menu addItemWithTitle:@"Stop speaking" action:@selector(reset:) keyEquivalent:@""].target=self;
    [menu addItemWithTitle:@"Quit Skyvoice" action:@selector(terminate:) keyEquivalent:@"q"].target=NSApp;
}
-(void)toggle:(id)sender {
    enabled=!enabled;[self reset:nil];
    [NSUserDefaults.standardUserDefaults removeObjectForKey:@"ResumeAfterPermission"];
    if(enabled&&!CGPreflightScreenCaptureAccess()){
        [NSUserDefaults.standardUserDefaults setBool:YES forKey:@"ResumeAfterPermission"];
        CGRequestScreenCaptureAccess();
    }
    [self refresh];
}
-(void)playbackChanged:(NSString *)message {
    busy=[message isEqual:@"Speaking"] || [message isEqual:@"Preparing voice…"];
    if(!busy && ![message isEqual:@"Ready"]){
        Feed *failed=feeds[lastWindow];
        if(failed && failed->bubble.spoken==lastAnswer.UTF8String)failed->bubble.spoken.clear();
        lastAnswer=nil;
    }
    [self state:message];
}
-(void)detach:(NSNumber*)key {
    Feed *feed=feeds[key];
    if(!feed)return;
    [feed->settle invalidate];
    if(!detachedWindows)detachedWindows=[NSMutableDictionary new];
    if(detachedWindows.count>=16)[detachedWindows removeObjectForKey:detachedWindows.allKeys.firstObject];
    NSString *prior=@(feed->bubble.spoken.c_str());
    detachedWindows[key]=feed->baseline ?: @(prior.hash);
    [feeds removeObjectForKey:key];
    [feed->stream stopCaptureWithCompletionHandler:nil];
}
-(void)audioDeviceChanged {
    AudioDeviceID current=outputDevice();
    if(current==device && !busy)return;
    device=current;
    if(busy){
        [voice stop];
        busy=NO;
        if(enabled)[self state:[NSString stringWithFormat:@"Listening · %lu overlays",(unsigned long)feeds.count]];
    }
    if(getenv("SKYVOICE_DIAG"))
        fprintf(stderr,"[%.2f] diag event=audio_device_changed\n",NSProcessInfo.processInfo.systemUptime);
}
-(void)reset:(id)sender {
    ++generation;
    for(NSNumber *key in feeds.allKeys)[self detach:key];
    [voice stop];
    [detachedWindows removeAllObjects];
    busy=connecting=scanned=NO;
    owner=nil;lastWindow=nil;lastAnswer=nil;
    [self state:enabled?@"Waiting for Skydive":@"Paused"];
}
-(void)refreshDisplays:(id)sender {
    ++generation;connecting=NO;
    for(NSNumber *key in feeds.allKeys)[self detach:key];
    scanned=NO;
    [self refresh];
}
-(void)refresh {
    if(!enabled)return;
    if(!available()||!CGPreflightScreenCaptureAccess()){
        if(owner||connecting)[self reset:nil];
        [self state:available()?@"Allow Screen Recording":@"Locked"];return;
    }
    if([NSUserDefaults.standardUserDefaults boolForKey:@"ResumeAfterPermission"])
        [NSUserDefaults.standardUserDefaults removeObjectForKey:@"ResumeAfterPermission"];
    if(owner.terminated)[self reset:nil];
    if(!owner)owner=[NSRunningApplication runningApplicationsWithBundleIdentifier:@"com.openai.sky.dive"].firstObject;
    if(!owner||connecting)return;
    // Compare window IDs first. Only enumerate shareable content when a new
    // Skydive overlay appears. Do not tear down other displays or playback.
    NSArray *windows=CFBridgingRelease(CGWindowListCopyWindowInfo(kCGWindowListOptionOnScreenOnly|kCGWindowListExcludeDesktopElements,0));
    if(!windows)return;
    NSMutableSet *wanted=[NSMutableSet new];
    for(NSDictionary *info in windows){
        if([info[@"kCGWindowOwnerPID"] intValue]!=owner.processIdentifier ||
           [info[@"kCGWindowLayer"] intValue]!=102)continue;
        NSDictionary *size=info[@"kCGWindowBounds"];
        if([size[@"Width"] doubleValue]>=600 && [size[@"Height"] doubleValue]>=400)
            [wanted addObject:info[@"kCGWindowNumber"]];
    }
    for(NSNumber *key in feeds.allKeys){
        if(![wanted containsObject:key])[self detach:key];
        else [wanted removeObject:key];
    }
    if(!wanted.count){
        scanned=YES;
        if(!feeds.count&&!busy)[self state:@"Waiting for overlay"];
        return;
    }
    connecting=YES;
    NSUInteger token=generation;
    [SCShareableContent getShareableContentExcludingDesktopWindows:YES onScreenWindowsOnly:YES completionHandler:^(SCShareableContent *content,NSError *err){
        dispatch_async(dispatch_get_main_queue(),^{
            if(token!=self->generation)return;
            self->connecting=NO;
            if(err){if(!self->feeds.count)[self state:@"Capture unavailable"];return;}
            for(SCWindow *w in content.windows){
                if(![wanted containsObject:@(w.windowID)] || !w.onScreen ||
                   w.owningApplication.processID!=self->owner.processIdentifier ||
                   w.windowLayer!=102 || w.title.length)continue;
                [self attach:w];
            }
            self->scanned=YES;
        });
    }];
}
-(Feed*)newFeedForWindow:(NSNumber*)key {
    Feed *feed=[Feed new];
    // A window can return with a new answer already in its first frame.
    feed->baseline=detachedWindows[key];
    feed->bubble.initial=!scanned && !feed->baseline;
    [detachedWindows removeObjectForKey:key];
    return feed;
}
-(void)attach:(SCWindow*)w {
    NSNumber *key=@(w.windowID);
    Feed *feed=[self newFeedForWindow:key];
    SCContentFilter *filter=[[SCContentFilter alloc]initWithDesktopIndependentWindow:w];
    size_t scale=std::max<size_t>(1,(size_t)llround(filter.pointPixelScale));
    feed->scale=scale;
    SCStreamConfiguration *config=[SCStreamConfiguration new];
    config.width=w.frame.size.width*filter.pointPixelScale;config.height=w.frame.size.height*filter.pointPixelScale;
    config.capturesAudio=NO;config.showsCursor=NO;config.ignoreShadowsSingleWindow=YES;
    config.backgroundColor=NSColor.clearColor.CGColor;
    config.pixelFormat=kCVPixelFormatType_32BGRA;config.minimumFrameInterval=CMTimeMake(1,5);config.queueDepth=3;
    SCStream *stream=[[SCStream alloc]initWithFilter:filter configuration:config delegate:self];
    StreamTap *tap=[StreamTap new];
    tap->owner=self; tap->windowKey=key; tap->scale=scale;
    if(![stream addStreamOutput:tap type:SCStreamOutputTypeScreen sampleHandlerQueue:frames error:nil]){
        [self state:@"Capture unavailable"];return;
    }
    feed->stream=stream;
    feed->tap=tap;
    feeds[key]=feed;
    [stream startCaptureWithCompletionHandler:^(NSError *e){
        dispatch_async(dispatch_get_main_queue(),^{
            if(self->feeds[key]!=feed)return;
            if(e){[self detach:key];[self state:@"Capture unavailable"];}
            else if(!self->busy){
                [self->voice prepare];
                [self state:[NSString stringWithFormat:@"Listening · %lu overlays",(unsigned long)self->feeds.count]];
            }
        });
    }];
}
-(void)stream:(SCStream*)s didStopWithError:(NSError*)e {
    dispatch_async(dispatch_get_main_queue(),^{
        for(NSNumber *key in self->feeds.allKeys){
            if(self->feeds[key]->stream==s){[self detach:key];break;}
        }
    });
}
-(void)stream:(SCStream*)s didOutputSampleBuffer:(CMSampleBufferRef)sample ofType:(SCStreamOutputType)type {
    @autoreleasepool {
        if(type!=SCStreamOutputTypeScreen||!CMSampleBufferIsValid(sample))return;
        NSArray *a=(__bridge NSArray*)CMSampleBufferGetSampleAttachmentsArray(sample,false);
        NSNumber *state=[a.firstObject objectForKey:SCStreamFrameInfoStatus];
        if(!state||state.integerValue!=SCFrameStatusComplete)return;
        CVPixelBufferRef b=CMSampleBufferGetImageBuffer(sample);
        if(!b)return;
        BOOL blank=NO;
        FrameDiag d{};
        NSString *text=readBubble(b,blank,0,&d);
        dispatch_async(dispatch_get_main_queue(),^{
            for(NSNumber *key in self->feeds){
                if(self->feeds[key]->stream==s){[self observe:text empty:blank window:key diag:&d];break;}
            }
        });
    }
}
-(void)logDiag:(const FrameDiag*)diag action:(const char*)action {
    if(!diag)return;
    NSString *line=formatFrameDiag(*diag,action);
    if(strcmp(action,"skip")==0)lastSkipDiag=line;
    if(getenv("SKYVOICE_DIAG") && ![lastLoggedDiag isEqual:line]){
        lastLoggedDiag=line;
        fprintf(stderr,"[%.2f] diag %s\n",NSProcessInfo.processInfo.systemUptime,line.UTF8String);
    }
}
-(void)observe:(NSString*)text empty:(BOOL)empty window:(NSNumber*)key {
    [self observe:text empty:empty window:key diag:nullptr];
}
-(void)observe:(NSString*)text empty:(BOOL)empty window:(NSNumber*)key diag:(const FrameDiag*)diag {
    Feed *feed=feeds[key];
    if(!feed)return;
    FrameDiag localDiag=diag?*diag:FrameDiag{};
    // A lone glyph can be a window decoration misread during animation.
    // Treat it as unreadable so it also cancels a pending candidate.
    if(text && [text rangeOfString:@"^(?:[^\\p{L}\\p{N}]*[A-Za-z])?[^\\p{L}\\p{N}]*$"
                            options:NSRegularExpressionSearch].location!=NSNotFound){
        text=nil;
        if(diag)localDiag.ocrReject="lone_glyph";
    }
    Bubble &bubble=feed->bubble;
    bool wasInitial=bubble.initial;
    if(feed->baseline && text.length){
        if(feed->baseline.unsignedIntegerValue==text.hash)bubble.initial=true;
        feed->baseline=nil;
    }
    auto prior=bubble.pending;
    bubble.observe(text.UTF8String?:"",NSProcessInfo.processInfo.systemUptime,empty);
    const char *action=empty?"blank":(!text?"skip":(wasInitial||bubble.pending.empty()?"baseline_or_same":"pending"));
    if(diag && !(empty && feed->lastBlank))[self logDiag:&localDiag action:action];
    feed->lastBlank=empty;
    if(empty && !busy && [status isEqual:@"Skipped uncertain layout"]){
        BOOL anyNonBlank=NO;
        for(Feed *f in feeds.allValues){if(!f->lastBlank){anyNonBlank=YES;break;}}
        if(!anyNonBlank)[self state:[NSString stringWithFormat:@"Listening · %lu overlays",(unsigned long)feeds.count]];
    }
    if(!busy && !empty && !text)[self state:@"Skipped uncertain layout"];
    if(bubble.pending==prior)return;
    [feed->settle invalidate];
    if(bubble.pending.empty())return;
    // A tentative OCR change must never silence playback.
    if(!busy)[self state:@"Checking answer"];
    feed->settle=[NSTimer scheduledTimerWithTimeInterval:.6 repeats:NO block:^(NSTimer *timer){
        Feed *active=self->feeds[key];
        if(!active || active->settle!=timer || !available() || self->owner.terminated)return;
        double now=NSProcessInfo.processInfo.systemUptime;
        auto answer=active->bubble.take(now);
        if(answer.empty())return;
        NSString *line=@(answer.c_str());
        if(![key isEqual:self->lastWindow] && [line isEqual:self->lastAnswer] && now-self->lastStart<2)return;
        self->device=outputDevice();
        if(!self->voice.safe()){active->bubble.spoken.clear();return;}
        self->lastWindow=key;
        self->lastAnswer=line;
        self->lastStart=now;
        self->lastSkipDiag=nil;
        self->replies++;
        if(getenv("SKYVOICE_DIAG"))
            fprintf(stderr,"[%.2f] diag action=speak chars=%lu\n",now,(unsigned long)line.length);
        [self->voice speak:line voice:@"Heart"];
    }];
}
-(void)applicationWillTerminate:(NSNotification*)note{[self reset:nil];}
@end
int main(){@autoreleasepool{
    signal(SIGPIPE,SIG_IGN);
    NSApplication *app=NSApplication.sharedApplication;
    NS_VALID_UNTIL_END_OF_SCOPE Overlay *reader=[Overlay new];app.delegate=reader;[app run];return 0;
}}
