#import "../Sources/Probe.mm"
static bool matched=false;
static void event(AXObserverRef, AXUIElementRef element, CFStringRef notification, CFDictionaryRef info, void *) {
    @autoreleasepool {
        NSString *name = (__bridge NSString *)notification;
        NSDictionary *fields = (__bridge NSDictionary *)info;
        id role = attr((__bridge id)element,kAXRoleAttribute);
        if (![role isKindOfClass:NSString.class]) return;
        bool example=false;
        for (id value in fields.allValues)
            if ([value isKindOfClass:NSString.class] && [value localizedCaseInsensitiveContainsString:@"blue door"]) example=true;
        if ([role isEqual:@"AXStaticText"] || [role isEqual:@"AXGroup"] || [role isEqual:@"AXWindow"]) {
            id node=(__bridge id)element;
            for (NSString *k in @[@"AXValue",@"AXTitle",@"AXDescription",@"AXHelp"]) {
                id v=attr(node,(__bridge CFStringRef)k);
                if (![v isKindOfClass:NSString.class] || ![v length]) continue;
                if ([v localizedCaseInsensitiveContainsString:@"blue door"]) {
                    printf("test in %s prompt=%d exact=%d ",k.UTF8String,
                        [v localizedCaseInsensitiveContainsString:@"reply only"],
                        [v isEqual:@"The blue door is open."]);
                    example=true;
                } else if ([v isEqual:@"Control computer"]) printf("placeholder ");
                else printf("%s length %lu ",k.UTF8String,(unsigned long)[v length]);
            }
            if ([role isEqual:@"AXStaticText"]) {
                for (int i=0;node && i<9;i++) {
                    NSString *r=attr(node,kAXRoleAttribute);
                    printf("%s%s/",r.UTF8String,attr(node,kAXIdentifierAttribute)?"-id":"");
                    node=attr(node,kAXParentAttribute);
                }
            }
        }
        printf("%s %s %s\n",name.UTF8String,[role UTF8String],example?"test phrase":"");
        matched |= example;
        fflush(stdout);
    }
}
int main() { @autoreleasepool {
    NSRunningApplication *app = [NSRunningApplication runningApplicationsWithBundleIdentifier:@"com.openai.sky.dive"].firstObject;
    if (!app || !AXIsProcessTrusted()) return 2;
    AXObserverRef observer;
    if (AXObserverCreateWithInfoCallback(app.processIdentifier,event,&observer)!=kAXErrorSuccess) return 3;
    AXUIElementRef root = AXUIElementCreateApplication(app.processIdentifier);
    for (NSString *name in @[@"AXAnnouncementRequested",@"AXWindowCreated",@"AXCreated",@"AXValueChanged",@"AXLayoutChanged",@"AXTitleChanged",@"AXLiveRegionChanged"]) {
        printf("%s %d\n",name.UTF8String,AXObserverAddNotification(observer,root,(__bridge CFStringRef)name,nullptr));
    }
    CFRunLoopAddSource(CFRunLoopGetCurrent(),AXObserverGetRunLoopSource(observer),kCFRunLoopDefaultMode);
    fflush(stdout);
    double until = NSProcessInfo.processInfo.systemUptime+150;
    while(NSProcessInfo.processInfo.systemUptime < until) { @autoreleasepool {
        CFRunLoopRunInMode(kCFRunLoopDefaultMode,.12,false);
        if ([examplePath() length]) {
            printf("test answer at %s\n",examplePath().UTF8String);
            matched=true;
            fflush(stdout);
            break;
        }
    }}
    CFRelease(root);
    CFRelease(observer);
    return matched?0:1;
}}
