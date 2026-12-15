// Integration fixture for the fixed blue-door exchange. No text values leave
// the process. Only role names, attribute names and match flags are printed.
#import "../Sources/Probe.mm"
static void inspect(id node, int depth, int &budget) {
    if (depth>15 || --budget<0) return;
    NSString *role = attr(node,kAXRoleAttribute);
    if (![role isKindOfClass:NSString.class]) return;
    printf("%*s%s",depth,"",role.UTF8String);
    bool editable=NO;
    AXUIElementRef ref=(__bridge AXUIElementRef)node;
    Boolean settable=false;
    if (AXUIElementIsAttributeSettable(ref,kAXValueAttribute,&settable)==kAXErrorSuccess) editable=settable;
    if (!editable && ![role isEqual:@"AXSecureTextField"]) {
        for (NSString *key in @[@"AXValue",@"AXTitle",@"AXHelp",@"AXDescription",@"AXIdentifier",@"AXLabel"]) {
            id v=attr(node,(__bridge CFStringRef)key);
            if (![v isKindOfClass:NSString.class] || ![v length]) continue;
            printf(" %s",key.UTF8String);
            for (NSString *known in @[@"Control computer",@"Skydive Launcher",@"Skydive composer backdrop",@"Stop Skydive",@"Speak to Skydive",@"Start Voice",@"Instructions",@"Ask anything",@"Follow up",@"Stop Voice",@"Skydive"]) if ([v isEqual:known]) printf("=%s",known.UTF8String);
            if ([v localizedCaseInsensitiveContainsString:@"blue door"]) printf("=contains-test");
            if ([v localizedCaseInsensitiveContainsString:@"reply only"]) printf("=prompt");
            if ([v localizedCaseInsensitiveContainsString:@"assistant"]) printf("=assistant");
            if ([v localizedCaseInsensitiveContainsString:@"response"]) printf("=response");
        }
    } else printf(" editable");
    if ([role isEqual:@"AXUnknown"] || [role isEqual:@"AXWindow"]) {
        CFArrayRef keys=nullptr;
        AXUIElementCopyAttributeNames(ref,&keys);
        for (NSString *name in CFBridgingRelease(keys)) {
            if ([name containsString:@"Text"] || [name containsString:@"Content"] || [name containsString:@"Child"]) printf(" %s",name.UTF8String);
        }
    }
    puts("");
    if (editable) return;
    id children=attr(node,kAXChildrenAttribute);
    if ([children isKindOfClass:NSArray.class]) for(id child in children) inspect(child,depth+1,budget);
}
int main(){ @autoreleasepool {
    if (!AXIsProcessTrusted()) {puts("Test host not trusted");return 2;}
    if (examplePath()) puts("Matched fixed reply");
    for(NSRunningApplication *app in [NSRunningApplication runningApplicationsWithBundleIdentifier:@"com.openai.sky.dive"]) {
        id root=CFBridgingRelease(AXUIElementCreateApplication(app.processIdentifier));
        AXUIElementSetMessagingTimeout((__bridge AXUIElementRef)root,.15);
        int budget=250;
        for (id w in attr(root,kAXWindowsAttribute)) inspect(w,0,budget);
    }
}}
