#import "Playback.mm"
#import "Probe.mm"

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

@interface VoiceApp : NSObject <NSApplicationDelegate, NSMenuDelegate>
@end
@implementation VoiceApp {
    NSStatusItem *_icon;
    Playback *_speech;
    NSString *_voice, *_state;
    AudioDeviceID _output;
    NSTimer *_probe;
}
- (void)applicationDidFinishLaunching:(NSNotification *)notification {
    _icon = [NSStatusBar.systemStatusBar statusItemWithLength:NSSquareStatusItemLength];
    _icon.button.image = [NSImage imageWithSystemSymbolName:@"speaker.wave.2.circle" accessibilityDescription:@"Skyvoice"];
    _icon.menu = [NSMenu new];
    _icon.menu.delegate = self;
    _state = @"Paused";
    _voice = [NSUserDefaults.standardUserDefaults stringForKey:@"Voice"] ?: @"Heart";
    _speech = [Playback new];
    __weak VoiceApp *weakSelf = self;
    _speech.status = ^(NSString *s){ [weakSelf status:s]; };
    _speech.safe = ^BOOL{
        VoiceApp *owner = weakSelf;
        return owner && unlocked() && owner->_output && route()==owner->_output;
    };
    for (NSString *name in @[NSWorkspaceWillSleepNotification, NSWorkspaceSessionDidResignActiveNotification]) {
        [NSWorkspace.sharedWorkspace.notificationCenter addObserver:self selector:@selector(cancel:) name:name object:nil];
    }
    [NSDistributedNotificationCenter.defaultCenter addObserver:self selector:@selector(cancel:)
        name:@"com.apple.screenIsLocked" object:nil suspensionBehavior:NSNotificationSuspensionBehaviorDeliverImmediately];
    AudioObjectPropertyAddress address = {kAudioHardwarePropertyDefaultOutputDevice,
        kAudioObjectPropertyScopeGlobal,kAudioObjectPropertyElementMain};
    AudioObjectAddPropertyListenerBlock(kAudioObjectSystemObject,&address,dispatch_get_main_queue(),
        ^(UInt32, const AudioObjectPropertyAddress *){ [weakSelf cancel:nil]; });
    [self status:@"Paused"];
    if ([NSProcessInfo.processInfo.arguments containsObject:@"--verify-reply"]) {
        if (!AXIsProcessTrusted()) {
            NSDictionary *options = @{(__bridge NSString *)kAXTrustedCheckOptionPrompt:@YES};
            AXIsProcessTrustedWithOptions((__bridge CFDictionaryRef)options);
        }
        [self verify:nil];
    }
}
- (void)status:(NSString *)message {
    if ([_state isEqualToString:message]) return;
    if ([NSProcessInfo.processInfo.arguments containsObject:@"--verify-reply"])
        fprintf(stderr, "%s\n", message.UTF8String);
    _state = message;
    _icon.button.toolTip = [@"Skyvoice · " stringByAppendingString:message];
}
- (void)cancel:(id)sender {
    [_probe invalidate];
    _probe = nil;
    [_speech stop];
    [self status:@"Paused"];
}
- (void)preview:(id)sender {
    [self cancel:nil];
    _output = route();
    if (!_output) return [self status:@"No output device"];
    [_speech speak:@"You have time for a coffee. Your next meeting starts in twenty minutes, and the notes are ready." voice:_voice];
}
- (void)choose:(NSMenuItem *)sender {
    [self cancel:nil];
    _voice = sender.title;
    [NSUserDefaults.standardUserDefaults setObject:_voice forKey:@"Voice"];
}
- (void)verify:(id)sender {
    [self cancel:nil];
    if (!AXIsProcessTrusted() && ![NSProcessInfo.processInfo.arguments containsObject:@"--verify-reply"]) {
        NSDictionary *options = @{(__bridge NSString *)kAXTrustedCheckOptionPrompt:@YES};
        AXIsProcessTrustedWithOptions((__bridge CFDictionaryRef)options);
        return [self status:@"Allow Accessibility, then retry"];
    }
    [self status:@"Waiting for the test reply…"];
    NSDate *until = [NSDate dateWithTimeIntervalSinceNow:120];
    _probe = [NSTimer timerWithTimeInterval:.4 repeats:YES block:^(NSTimer *timer) {
        if (!unlocked()) return [self cancel:nil];
        if (!AXIsProcessTrusted()) {
            if (until.timeIntervalSinceNow <= 0) [timer invalidate];
            return [self status:@"Allow Accessibility, then retry"];
        }
        NSString *path = examplePath();
        if (path || until.timeIntervalSinceNow <= 0) {
            [timer invalidate];
            self->_probe = nil;
            [self status:path ? [@"Test matched " stringByAppendingString:path] : @"Test reply not detected"];
        }
    }];
    [NSRunLoop.mainRunLoop addTimer:_probe forMode:NSRunLoopCommonModes];
}
- (NSMenuItem *)item:(NSString *)title action:(SEL)action {
    NSMenuItem *item = [_icon.menu addItemWithTitle:title action:action keyEquivalent:@""];
    item.target = self;
    return item;
}
- (void)menuNeedsUpdate:(NSMenu *)menu {
    [menu removeAllItems];
    [self item:@"Skyvoice  ·  Development" action:NULL];
    [self item:_state action:NULL];
    [self item:@"Automatic reading awaits reply verification" action:NULL];
    [menu addItem:NSMenuItem.separatorItem];
    [self item:@"Check for test reply" action:@selector(verify:)];
    [self item:@"Stop" action:@selector(cancel:)];
    [menu addItem:NSMenuItem.separatorItem];
    for (NSString *voice in @[@"Heart",@"Emma",@"Michael"])
        [self item:voice action:@selector(choose:)].state = [voice isEqual:_voice] ? NSControlStateValueOn : NSControlStateValueOff;
    [self item:@"Preview voice" action:@selector(preview:)];
    [menu addItem:NSMenuItem.separatorItem];
    [self item:@"Quit Skyvoice" action:@selector(quit:)].keyEquivalent = @"q";
}
- (void)quit:(id)sender { [NSApp terminate:nil]; }
- (void)applicationWillTerminate:(NSNotification *)note { [self cancel:nil]; }
@end

int main() {
    @autoreleasepool {
        signal(SIGPIPE,SIG_IGN);
        NSApplication *app = NSApplication.sharedApplication;
        NS_VALID_UNTIL_END_OF_SCOPE VoiceApp *delegate = [VoiceApp new];
        app.delegate = delegate;
        [app run];
    }
}
