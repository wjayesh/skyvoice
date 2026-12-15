#import "Match.h"
#import "../Sources/Playback.mm"
static BOOL unlocked() {
    NSDictionary *info = CFBridgingRelease(CGSessionCopyCurrentDictionary());
    return [info[(__bridge NSString *)kCGSessionOnConsoleKey] boolValue] &&
           ![info[@"CGSSessionScreenIsLocked"] boolValue];
}

static AudioDeviceID route() {
    AudioObjectPropertyAddress address = {kAudioHardwarePropertyDefaultOutputDevice,
        kAudioObjectPropertyScopeGlobal,kAudioObjectPropertyElementMain};
    AudioDeviceID device = 0;
    UInt32 size = sizeof(device);
    return AudioObjectGetPropertyData(kAudioObjectSystemObject,&address,0,nullptr,&size,&device)==noErr ? device : 0;
}

@interface Mirror : NSObject <NSApplicationDelegate,NSTextFieldDelegate>
@end
@implementation Mirror {
    NSWindow *panel;
    NSTextField *field, *state;
    Playback *player;
    NSTimer *settle;
    NSStatusItem *item;
    NSTextField *last;
    NSUInteger received;
}
- (void)applicationDidFinishLaunching:(NSNotification *)notification {
    NSRect screen = NSScreen.mainScreen.visibleFrame;
    panel = [[NSWindow alloc] initWithContentRect:NSMakeRect(NSMaxX(screen)-345,NSMaxY(screen)-148,325,112)
        styleMask:NSWindowStyleMaskTitled|NSWindowStyleMaskClosable backing:NSBackingStoreBuffered defer:NO];
    panel.title = @"Skyvoice Test";
    panel.releasedWhenClosed = NO;
    panel.level = NSFloatingWindowLevel;
    panel.collectionBehavior = NSWindowCollectionBehaviorCanJoinAllSpaces;
    state = [NSTextField labelWithString:@"Waiting for test reply"];
    state.frame = NSMakeRect(15,77,295,22);
    field = [[NSTextField alloc] initWithFrame:NSMakeRect(15,14,295,28)];
    field.placeholderString = @"Skyvoice reply";
    field.delegate = self;
    field.allowsEditingTextAttributes = NO;
    last = [NSTextField labelWithString:@"Blue door test only"];
    last.frame = NSMakeRect(15,48,295,22);
    [panel.contentView addSubview:last];
    [panel.contentView addSubview:state];
    [panel.contentView addSubview:field];
    panel.restorable = NO;
    player = [Playback new];
    item = [NSStatusBar.systemStatusBar statusItemWithLength:NSVariableStatusItemLength];
    item.button.title = @"Skyvoice Test";
    item.menu = [NSMenu new];
    for (NSString *title in @[@"Show receiver", @"Stop and clear", @"Quit receiver"]) {
        SEL action = [title hasPrefix:@"Show"] ? @selector(show:) :
                     [title hasPrefix:@"Stop"] ? @selector(clear:) : @selector(quit:);
        [item.menu addItemWithTitle:title action:action keyEquivalent:@""].target = self;
    }
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(clear:) name:NSWindowWillCloseNotification object:panel];
    [NSDistributedNotificationCenter.defaultCenter addObserver:self selector:@selector(clear:) name:@"com.apple.screenIsLocked" object:nil];
    [NSWorkspace.sharedWorkspace.notificationCenter addObserver:self selector:@selector(clear:) name:NSWorkspaceWillSleepNotification object:nil];
    AudioObjectPropertyAddress address = {kAudioHardwarePropertyDefaultOutputDevice,
        kAudioObjectPropertyScopeGlobal,kAudioObjectPropertyElementMain};
    __weak Mirror *weakSelf = self;
    AudioObjectAddPropertyListenerBlock(kAudioObjectSystemObject,&address,dispatch_get_main_queue(),
        ^(UInt32, const AudioObjectPropertyAddress *){ [weakSelf clear:nil]; });
    [self show:nil];
}
- (void)show:(id)sender { [panel orderFrontRegardless]; }
- (BOOL)applicationShouldHandleReopen:(NSApplication *)app hasVisibleWindows:(BOOL)visible {
    [self show:nil];
    return YES;
}
- (void)quit:(id)sender { [NSApp terminate:nil]; }
- (void)clear:(id)sender {
    [settle invalidate];
    [player stop];
    [field abortEditing];
    field.stringValue = @"";
    state.stringValue = @"Ready for test reply";
    last.stringValue = @"Blue door test only";
}
- (void)controlTextDidChange:(NSNotification *)note {
    [settle invalidate];
    state.stringValue = @"Receiving text…";
    settle = [NSTimer scheduledTimerWithTimeInterval:0.35 repeats:NO block:^(NSTimer *timer){
        [self receive];
    }];
}
- (void)receive {
    BOOL matched = matchesExample(field.stringValue);
    [field abortEditing];
    field.stringValue = @"";
    if (!panel.visible || !unlocked()) return [self clear:nil];
    if (!matched) {
        state.stringValue = @"Skipped · expected blue door test";
        return;
    }
    last.stringValue = example;
    AudioDeviceID device = route();
    if (!device) { state.stringValue = @"No output device"; return; }
    player.safe = ^BOOL{ return unlocked() && device == route(); };
    NSTextField *label = state;
    NSUInteger number = ++received;
    player.status = ^(NSString *s){
        label.stringValue = [NSString stringWithFormat:@"Reply %lu · %@",(unsigned long)number,s];
    };
    [player speak:example voice:@"Heart"];
}
- (void)applicationWillTerminate:(NSNotification *)note {[self clear:nil];}
@end
int main(){@autoreleasepool{
    signal(SIGPIPE,SIG_IGN);
    NSApplication *app = NSApplication.sharedApplication;
    NS_VALID_UNTIL_END_OF_SCOPE Mirror *receiver = [Mirror new];
    app.delegate = receiver;
    [app run];
    return 0;
}}
