#import <Foundation/Foundation.h>
static NSString *const example = @"The blue door is open.";
static BOOL matchesExample(NSString *input) {
    NSString *text = [input stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if ([text hasSuffix:@"."]) text = [text substringToIndex:text.length-1];
    return [text.lowercaseString isEqual:@"the blue door is open"];
}
