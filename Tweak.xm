// GSAPortSession
// GSAPort only registers its handler with +[NSURLProtocol registerClass:], which
// NSURLSession objects created from a configuration ignore. This tweak adds
// GSAPort's handler class (GSAPortProtocol) to every new session configuration.
// It does nothing if GSAPort is not loaded in the current process.

#import <Foundation/Foundation.h>

static NSURLSessionConfiguration *GSAPatchConfig(NSURLSessionConfiguration *cfg) {
    Class proto = NSClassFromString(@"GSAPortProtocol");
    if (!proto || !cfg) return cfg;

    NSArray *old = cfg.protocolClasses;
    if ([old containsObject:proto]) return cfg;

    NSMutableArray *list = [NSMutableArray arrayWithObject:proto];
    if (old) [list addObjectsFromArray:old];
    cfg.protocolClasses = list;

    NSLog(@"[GSAPortSession] added GSAPortProtocol to a session configuration in %@",
          [[NSProcessInfo processInfo] processName]);
    return cfg;
}

%hook NSURLSession

+ (NSURLSession *)sessionWithConfiguration:(NSURLSessionConfiguration *)configuration {
    return %orig(GSAPatchConfig(configuration));
}

+ (NSURLSession *)sessionWithConfiguration:(NSURLSessionConfiguration *)configuration
                                  delegate:(id)delegate
                             delegateQueue:(NSOperationQueue *)queue {
    return %orig(GSAPatchConfig(configuration), delegate, queue);
}

%end

%ctor {
    NSLog(@"[GSAPortSession] loaded in %@ (GSAPortProtocol %@)",
          [[NSProcessInfo processInfo] processName],
          NSClassFromString(@"GSAPortProtocol") ? @"found" : @"NOT found");
}
