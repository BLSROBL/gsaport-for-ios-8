// GSAPortSession
// 1) GSAPort only registers its handler with +[NSURLProtocol registerClass:], which
//    NSURLSession objects created from a configuration ignore. This tweak adds 
//    GSAPort's handler class (GSAPortProtocol) to every new session configuration.
// 2) NSURLSession hands request bodies over as an HTTPBodyStream, but GSAPort only
//    reads HTTPBody (and crashed accountsd with "data parameter is nil").
//    This tweak turns the stream into HTTPBody before GSAPort sees the request.
// It does nothing if GSAPort is not loaded in the current process.

#import <Foundation/Foundation.h>
#import <objc/runtime.h>

@interface GSAPortProtocol : NSURLProtocol
@end

static char kGSABodyKey;

static NSData *GSAReadStream(NSInputStream *stream) {
    NSData *cached = objc_getAssociatedObject(stream, &kGSABodyKey);
    if (cached) return cached;
    NSMutableData *data = [NSMutableData data];
    [stream open];
    uint8_t buf[4096];
    NSInteger n;
    while ((n = [stream read:buf maxLength:sizeof(buf)]) > 0) {
        [data appendBytes:buf length:(NSUInteger)n];
    }
    [stream close];
    objc_setAssociatedObject(stream, &kGSABodyKey, data, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return data;
}

static NSURLRequest *GSAWithBody(NSURLRequest *req) {
    if (!req || req.HTTPBody || !req.HTTPBodyStream) return req;
    NSData *body = GSAReadStream(req.HTTPBodyStream);
    NSMutableURLRequest *m = [req mutableCopy];
    m.HTTPBody = body;
    NSLog(@"[GSAPortSession] moved HTTPBodyStream into HTTPBody (%lu bytes) for %@",
          (unsigned long)body.length, req.URL.path);
    return m;
}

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

%group GSAHooks
%hook GSAPortProtocol

+ (BOOL)canInitWithRequest:(NSURLRequest *)request {
    // A login request with no body at all would crash GSAPort: leave it alone.
    NSString *path = request.URL.path;
    if (!request.HTTPBody && !request.HTTPBodyStream &&
        ([path hasSuffix:@"/loginDelegates"] || [path hasSuffix:@"/login_or_create_account"])) {
        NSLog(@"[GSAPortSession] skipping body-less request for %@", path);
        return NO;
    }
    return %orig;
}

+ (NSURLRequest *)canonicalRequestForRequest:(NSURLRequest *)request {
    return %orig(GSAWithBody(request));
}

%end
%end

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
    Class proto = objc_getClass("GSAPortProtocol");
    NSLog(@"[GSAPortSession] loaded in %@ (GSAPortProtocol %@)",
          [[NSProcessInfo processInfo] processName], proto ? @"found" : @"NOT found");
    if (proto) {
        %init(GSAHooks, GSAPortProtocol = proto);
    }
    %init;
}
