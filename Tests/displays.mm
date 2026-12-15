#define main overlayProgram
#import "../Sources/Overlay.mm"
#undef main
#include <cassert>

@interface TestVoice : Playback
@property(nonatomic) NSUInteger spoken, stopped;
@end
@implementation TestVoice
-(void)speak:(NSString*)text voice:(NSString*)name { self.spoken++; }
-(void)stop { self.stopped++; }
@end

static void settle() {
    [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.75]];
}

int main(){@autoreleasepool{
    Overlay *app=[Overlay new];
    TestVoice *voice=[TestVoice new];
    voice.safe=^BOOL{return YES;};
    [app setValue:voice forKey:@"voice"];
    [app setValue:NSRunningApplication.currentApplication forKey:@"owner"];
    NSMutableDictionary *feeds=[@{@1:[Feed new],@2:[Feed new]} mutableCopy];
    [app setValue:feeds forKey:@"feeds"];
    [app observe:@"Existing" empty:NO window:@1];
    [app observe:nil empty:YES window:@2];
    [app observe:@"New text" empty:NO window:@1];
    [app observe:@"New text" empty:NO window:@2];
    settle();
    assert(voice.spoken==1);
    [app observe:@"Unstable" empty:NO window:@1];
    [app observe:nil empty:NO window:@1];
    [app observe:@"Next reply" empty:NO window:@2];
    [app detach:@1];
    settle();
    assert(voice.spoken==2 && !voice.stopped);
    [app setValue:@YES forKey:@"scanned"];
    // Mission Control hides both windows, then restores the same content.
    [app detach:@2];
    feeds[@2]=[app newFeedForWindow:@2];
    [app observe:@"Next reply" empty:NO window:@2];
    settle();
    assert(voice.spoken==2);
    [app observe:nil empty:YES window:@2];
    [app observe:@" H. " empty:NO window:@2];
    assert([[app valueForKey:@"status"] isEqual:@"Skipped uncertain layout"]);
    [app observe:nil empty:YES window:@2];
    assert([[app valueForKey:@"status"] isEqual:@"Listening · 1 overlays"]);
    settle();
    assert(voice.spoken==2);
    [app observe:@"Hi" empty:NO window:@2];
    settle();
    assert(voice.spoken==3);
    [app observe:@"7" empty:NO window:@2];
    settle();
    assert(voice.spoken==4);
    [app detach:@2];
    feeds[@2]=[app newFeedForWindow:@2];
    [app observe:@"Fresh first frame" empty:NO window:@2];
    settle();
    assert(voice.spoken==5);
    // Audio output device switch while idle must NOT tear down feeds or suppress next reply.
    [app audioDeviceChanged];
    assert(feeds.count==1);
    [app observe:@"After audio switch" empty:NO window:@2];
    settle();
    assert(voice.spoken==6);
    [app observe:@"Should not play" empty:NO window:@2];
    [app reset:nil];
    settle();
    assert(voice.spoken==6 && voice.stopped==1);
    puts("Multiple displays, mirrored reply, transient OCR, detach, cancellation passed");
}}
