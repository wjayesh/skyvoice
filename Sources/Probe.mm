#import <Cocoa/Cocoa.h>
#import <ApplicationServices/ApplicationServices.h>

// Qualification only. Never return text or walk other apps. Skip the
// editable composer entirely, even when it contains the expected phrase.
static id attr(id node, CFStringRef key) {
    CFTypeRef value = nullptr;
    if (!node || AXUIElementCopyAttributeValue((__bridge AXUIElementRef)node,key,&value) != kAXErrorSuccess)
        return nil;
    return CFBridgingRelease(value);
}

static NSString *findExample(id node, NSString *path, int depth, int &budget, double until) {
    if (NSProcessInfo.processInfo.systemUptime > until || depth > 14 || --budget < 0) return nil;
    NSString *role = attr(node,kAXRoleAttribute);
    if (![role isKindOfClass:NSString.class]) return nil;
    if ([@[@"AXTextField",@"AXTextArea",@"AXComboBox",@"AXSecureTextField",@"AXMenuBar"] containsObject:role]) return nil;
    NSString *next = [path stringByAppendingFormat:@"/%@",role];
    if ([role isEqual:@"AXStaticText"] || [role isEqual:@"AXGroup"] || [role isEqual:@"AXButton"]) {
        for (NSString *key in @[@"AXValue",@"AXTitle",@"AXDescription"]) {
        id value = attr(node,(__bridge CFStringRef)key);
        if ([value isKindOfClass:NSString.class] &&
            [[value stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet]
                isEqual:@"The blue door is open."]) return [next stringByAppendingFormat:@"/%@",key];
        }
    }
    id items = attr(node,kAXChildrenAttribute);
    if (![items isKindOfClass:NSArray.class]) return nil;
    for (id child in items) {
        if (budget <= 0) break;
        NSString *found = findExample(child,next,depth+1,budget,until);
        if (found) return found;
    }
    return nil;
}

static NSString *examplePath() {
    if (!AXIsProcessTrusted()) return nil;
    for (NSRunningApplication *app in [NSRunningApplication runningApplicationsWithBundleIdentifier:@"com.openai.sky.dive"]) {
        if (app.terminated || app.hidden) continue;
        id root = CFBridgingRelease(AXUIElementCreateApplication(app.processIdentifier));
        AXUIElementSetMessagingTimeout((__bridge AXUIElementRef)root,.15);
        id windows = attr(root,kAXWindowsAttribute);
        if (![windows isKindOfClass:NSArray.class]) continue;
        int budget=240;
        double until = NSProcessInfo.processInfo.systemUptime+.35;
        for (id window in windows) {
            if ([attr(window,kAXMinimizedAttribute) boolValue]) continue;
            NSString *path = findExample(window,@"",0,budget,until);
            if (path) return path;
        }
    }
    return nil;
}
