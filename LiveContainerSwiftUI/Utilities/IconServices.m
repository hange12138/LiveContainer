//
//  IconServices.m
//  LiveContainer
//
//  Created by s s on 2026/1/15.
//

@import UIKit;
@import ObjectiveC;
@import UniformTypeIdentifiers;
#include <dlfcn.h>
#include <stdlib.h>
#include <TargetConditionals.h>
#import "LCUtils.h"

#define PrivClass(name) ((Class)objc_lookUpClass(#name))

@interface IFColor : NSObject
- (instancetype)initWithRed:(CGFloat)red green:(CGFloat)green blue:(CGFloat)blue alpha:(CGFloat)alpha;
- (instancetype)initWithCGColor:(CGColorRef)color;
@end

@interface IFBundle : NSObject
- (instancetype)initWithURL:(NSURL*)url;
- (NSDictionary*)iconDictionary;
@end

@interface IFImage : NSObject
- (CGImageRef)CGImage;
@end

@interface ISImageDescriptor : NSObject
@property (nonatomic, assign, readwrite) NSInteger appearance;
@property (nonatomic, assign, readwrite) NSInteger appearanceVariant NS_AVAILABLE_IOS(18_0);
@property (nonatomic, assign, readwrite) NSUInteger specialIconOptions NS_AVAILABLE_IOS(18_0);
@property (nonatomic, assign, readwrite) BOOL drawBorder;
@property (nonatomic, assign, readwrite) BOOL shouldApplyMask;
@property (atomic, assign, readwrite) BOOL ignoreCache;
@property (nonatomic, assign) CGFloat scale;
@property (nonatomic, strong, readwrite) IFColor *tintColor;
@property (nonatomic, assign, readwrite) NSUInteger variantOptions;
+ (instancetype)imageDescriptorNamed:(NSString *)name;
@end

@interface ISIcon : NSObject
- (CGImageRef)CGImageForImageDescriptor:(ISImageDescriptor *)imageDescriptor;
- (instancetype)initWithType:(NSString *)type;
- (id)prepareImageForDescriptor:(ISImageDescriptor *)imageDescriptor;
@end

@interface ISImageDescriptor (Sized)
- (instancetype)initWithSize:(CGSize)size scale:(CGFloat)scale;
@end

@interface ISImageResult : NSObject
- (CGImageRef)CGImage;
- (BOOL)placeholder;
@end

@interface ISConcreteIcon : ISIcon
@end

@interface ISBundleIcon : ISIcon

@property (readonly) NSString *tag;
@property (readonly) NSString *tagClass;
@property (readonly) NSString *type;
@property (readonly) NSURL *url;

+ (bool)supportsSecureCoding;

- (double)_aspectRatio;
- (id)_makeAppResourceProvider;
- (id)_makeDocumentResourceProvider;
- (id)description;
- (void)encodeWithCoder:(id)arg1;
- (id)initWithBundleURL:(id)arg1;
- (id)initWithBundleURL:(id)arg1 fileExtension:(id)arg2;
- (id)initWithBundleURL:(id)arg1 type:(id)arg2;
- (id)initWithBundleURL:(id)arg1 type:(id)arg2 tag:(id)arg3 tagClass:(id)arg4;
- (id)initWithCoder:(id)arg1;
- (id)makeResourceProvider;
- (id)tag;
- (id)tagClass;
- (id)type;
- (id)url;

@end

@interface ISGenerationRequest : NSObject
@property (retain) ISConcreteIcon *icon;
@property (retain) ISImageDescriptor *imageDescriptor;
@property unsigned long long lsDatabaseSequenceNumber;
@property (retain) NSUUID *lsDatabaseUUID;

+ (bool)supportsSecureCoding;

- (id)_decorationRecipeKeyFromType:(id)arg1;
- (void)encodeWithCoder:(id)arg1;
- (id)generateImage;
- (id)generateImageReturningRecordIdentifiers:(id*)arg1;
- (id)icon;
- (id)imageDescriptor;
- (id)init;
- (id)initWithCoder:(id)arg1;
- (unsigned long long)lsDatabaseSequenceNumber;
- (id)lsDatabaseUUID;
- (void)setIcon:(ISConcreteIcon*)arg1;
- (void)setImageDescriptor:(ISImageDescriptor*)arg1;
- (void)setLsDatabaseSequenceNumber:(unsigned long long)arg1;
- (void)setLsDatabaseUUID:(NSUUID*)arg1;

@end

@interface ISRecordResourceProvider : NSObject
-(id)initWithRecord:(id)arg1 options:(unsigned long long)arg2 ;
-(void)resolveResources;
-(id)suggestedRecipe;
-(void)setSuggestedRecipe:(id)suggestedRecipe;
-(void)setResourceType:(NSUInteger)type;
-(void)setIconShape:(NSUInteger)type; // below ios 17
@end

@interface ISBundleResourceProvider : NSObject
- (id)initWithBundle:(id)arg1 options:(unsigned long long)arg2;
@end

@interface ISiOSAppRecipe : NSObject
- (instancetype)init;
@end


@interface LSApplicationRecordFake : NSObject
@property NSBundle* bundle;
@end

/// LaunchServices' record for an installed app, asked
/// for a system app's bundle URL and icon: both come
/// from the daemon, so neither needs this app to read
/// outside its sandbox. Every use is guarded with
/// respondsToSelector: and @try, as none of this is
/// public API.
@interface LSApplicationProxy : NSObject
+ (instancetype)applicationProxyForIdentifier:(NSString*)identifier;
- (NSURL*)bundleURL;
- (NSData*)iconDataForVariant:(NSUInteger)variant;
@end

@interface UIImage(PrivateIcon)
+ (instancetype)_applicationIconImageForBundleIdentifier:(NSString*)bundleIdentifier format:(NSInteger)format scale:(CGFloat)scale;
@end

@interface UIImageAsset(private)
+(instancetype)_dynamicAssetNamed:(NSString*)arg1 generator:(UIImage* (^)(UIImageAsset *asset, UIImageConfiguration *config, UIImage *image))arg2 ;
@end

@interface UIImageConfiguration(private)
+(instancetype)_unspecifiedConfiguration;
@end


@implementation LSApplicationRecordFake
- (instancetype)initWithBundle:(NSBundle *)bundle {
    self.bundle = bundle;
    return self;
}
- (BOOL)_is_canProvideIconResources {
    return YES;
}
- (NSDictionary *)iconDictionary {
    IFBundle* ifBundle = [[PrivClass(IFBundle) alloc] initWithURL:self.bundle.bundleURL];
    return [ifBundle iconDictionary];
}
- (NSURL *)iconResourceBundleURL {
    return self.bundle.bundleURL;
}
- (NSData *)persistentIdentifier {
    return [NSData data];
}
- (NSUInteger) _IS_platformToIFPlatform {
    return 4;
}
- (id)appClipMetadata {
    return nil;
}

-(BOOL)isKindOfClass:(Class)aClass {
    const char* className = class_getName(aClass);
    if(strcmp(className, "LSBundleRecord") == 0) {
        return true;
    } else if (strcmp(className, "LSApplicationRecord") == 0) {
        return true;
    } else {
        return [super isKindOfClass:aClass];
    }
}

-(id)initWithURL:(id)arg1 allowPlaceholder:(BOOL)arg2 error:(id*)arg3 {
    return nil;
}

- (int)developerType {
    return 0;
}

@end


NSMutableSet<ISBundleIcon*>* iconsNeedToGenerateOriginalIcon;
@interface ISBundleIconFake : NSObject
@end

@implementation ISBundleIconFake

- (id)makeResourceProvider {
    NSURL* url = [(ISBundleIcon*)self url];
    NSBundle* bundle = [[NSBundle alloc] initWithURL:url];
    
    if([iconsNeedToGenerateOriginalIcon containsObject:(ISBundleIcon *)self]) {
//        return [[PrivClass(ISBundleResourceProvider) alloc] initWithBundle:bundle options:0];
        return [self makeResourceProviderOrignal];
    }
    
    // to make IconServices generate an app icon, we need ISRecordResourceProvider instead of ISBundleResourceProvider, but it requires a LSApplicationRecord, so we create a fake LSApplicationRecordFake with necessary methods to make it initialize correctly
    LSApplicationRecordFake* record = [[LSApplicationRecordFake alloc] initWithBundle:bundle];
    ISRecordResourceProvider* provider = [[PrivClass(ISRecordResourceProvider) alloc] initWithRecord:record options:0];
    
    if(@available(iOS 17.0, *)) {
        // set suggestedRecipe so -[ISRecipeFactory _recipe] skips all checks and directly use ISiOSAppRecipe
        [provider setSuggestedRecipe:[[PrivClass(ISiOSAppRecipe) alloc] init]];
        [provider setResourceType:1];
    } else {
        // force IconShape to 7 so a ISiOSAppRecipe will eventually generate in -[ISGenerationRequest generateImageReturningRecordIdentifiers:]
        // 0x1a04c116c(x26, &sel_setShape:, 0x1a04c116c(x0_37, &sel_iconShape))
        // shape - 1 > 5 -> ISiOSAppRecipe
        [provider setIconShape:7];
    }
    return provider;
}

- (id)makeResourceProviderOrignal {
    return nil;
}

@end

@interface IFBundleFake : NSObject
@end

@implementation IFBundleFake
- (NSUInteger)platform {
    return 4;
}
@end

BOOL saveCGImage(CGImageRef image, NSURL *url) {
    // 1. Define the file type (PNG is lossless)
    // For older systems, use kUTTypePNG
    CFStringRef type = (__bridge CFStringRef)(UTTypePNG.identifier);

    // 2. Create the image destination
    // We specify the URL, the file type, and a count of 1 image
    CGImageDestinationRef destination = CGImageDestinationCreateWithURL((__bridge CFURLRef)url, type, 1, NULL);
    
    if (!destination) {
        NSLog(@"Failed to create image destination");
        return NO;
    }

    // 3. Add the image to the destination
    // The third parameter is for options (like metadata or compression settings)
    CGImageDestinationAddImage(destination, image, NULL);

    // 4. Finalize the writing process
    BOOL success = CGImageDestinationFinalize(destination);
    
    // 5. Release the destination (Core Foundation objects require manual release)
    CFRelease(destination);
    
    return success;
}

CGImageRef loadCGImageFromURL(NSURL *url) {
    // 1. Create an image source from the URL
    // Passing NULL for options; you can pass a dictionary to hint at the file type
    CGImageSourceRef source = CGImageSourceCreateWithURL((__bridge CFURLRef)url, NULL);
    
    if (!source) {
        NSLog(@"Failed to create image source at: %@", url);
        return NULL;
    }

    // 2. Create the CGImage from the source at index 0
    // (Index 0 is the standard for single-image files like PNG/JPG)
    CGImageRef image = CGImageSourceCreateImageAtIndex(source, 0, NULL);
    
    // 3. Cleanup the source
    // Even though we created the image, we must release the source reference
    CFRelease(source);
    
    if (!image) {
        NSLog(@"Failed to create image from source");
        return NULL;
    }

    // Note: The caller is responsible for calling CFRelease(image) when finished!
    return image;
}

/// Whether an image can stand as a system app's
/// Home Screen icon: big enough (the drawn icon is
/// 60pt at the screen's scale, so anything under
/// 40px on a side is a placeholder speck) and
/// actually carrying artwork (lcHasIconContent:).
/// Size alone let a full-size black tile through —
/// generation without a border/mask handed one
/// back and it stood on the desktop as a black
/// square. Only the systemAppIcon routes below
/// apply this; guest generateIcon output is never
/// second-guessed.
static BOOL LCIsUsableIconImage(UIImage* image) {
    return image != nil && image.CGImage != NULL
        && CGImageGetWidth(image.CGImage) >= 40
        && CGImageGetHeight(image.CGImage) >= 40
        && [UIImage lcHasIconContent:image];
}

static int LCCompareLuminance(const void* a, const void* b) {
    float x = *(const float*)a, y = *(const float*)b;
    return (x > y) - (x < y);
}

@implementation UIImage(LiveContainer)

// IconServices graphic icon (Settings row artwork), as zc draws it; nil
// where the system has none, caller falls back to its own tile.
+ (instancetype)graphicIconOfType:(NSString *)type size:(CGFloat)size dark:(BOOL)dark {
    if(!dlopen("/System/Library/PrivateFrameworks/IconServices.framework/IconServices", RTLD_LAZY|RTLD_GLOBAL)) {
        return nil;
    }
    Class iconClass = PrivClass(ISTypeIcon);
    Class descriptorClass = PrivClass(ISImageDescriptor);
    if(![iconClass instancesRespondToSelector:@selector(initWithType:)] ||
       ![iconClass instancesRespondToSelector:@selector(prepareImageForDescriptor:)] ||
       ![descriptorClass instancesRespondToSelector:@selector(initWithSize:scale:)]) {
        return nil;
    }
    ISIcon* icon = [[iconClass alloc] initWithType:type];
    ISImageDescriptor* descriptor = [[descriptorClass alloc] initWithSize:CGSizeMake(size, size) scale:UIScreen.mainScreen.scale];
    if(@available(iOS 16.0, *)) {
        descriptor.appearance = dark ? 1 : 0;
    }
    ISImageResult* image = [icon prepareImageForDescriptor:descriptor];
    if(!image || ([image respondsToSelector:@selector(placeholder)] && [image placeholder])) {
        return nil;
    }
    CGImageRef imageRef = [image CGImage];
    if(!imageRef) {
        return nil;
    }
    return [UIImage imageWithCGImage:imageRef scale:descriptor.scale orientation:UIImageOrientationUp];
}

+ (BOOL)lcHasIconContent:(UIImage*)image {
    CGImageRef cgImage = image.CGImage;
    if(!cgImage) {
        return NO;
    }
    // Sample the whole icon down to 32x32
    // premultiplied RGBA: a masked icon's clear
    // corners read as black, as they do on screen
    // over nothing, and the thresholds below are
    // set with those corners counted.
    const size_t side = 32;
    const size_t count = side * side;
    uint8_t pixels[32 * 32 * 4] = {0};
    CGColorSpaceRef colorSpace = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(
        pixels, side, side, 8, side * 4, colorSpace,
        kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(colorSpace);
    if(!context) {
        return NO;
    }
    CGContextSetInterpolationQuality(context, kCGInterpolationMedium);
    CGContextDrawImage(context, CGRectMake(0, 0, side, side), cgImage);
    CGContextRelease(context);

    // The centre must be solid artwork, not a hole
    // or a transparent speck (central 2x2, so one
    // interpolated pixel cannot decide it).
    float centerAlpha = 0;
    for(size_t y = side / 2 - 1; y <= side / 2; y++) {
        for(size_t x = side / 2 - 1; x <= side / 2; x++) {
            centerAlpha += pixels[(y * side + x) * 4 + 3] / 255.0f;
        }
    }
    if(centerAlpha / 4 <= 0.95f) {
        return NO;
    }

    float luminance[32 * 32];
    size_t bright = 0, dark = 0;
    for(size_t i = 0; i < count; i++) {
        const uint8_t* pixel = pixels + i * 4;
        float value = (0.2126f * pixel[0] + 0.7152f * pixel[1]
                       + 0.0722f * pixel[2]) / 255.0f;
        luminance[i] = value;
        if(value > 0.65f) bright++;
        if(value < 0.45f) dark++;
    }
    qsort(luminance, count, sizeof(float), LCCompareLuminance);
    float p5 = luminance[(size_t)(0.05 * (count - 1))];
    float p95 = luminance[(size_t)(0.95 * (count - 1))];
    float brightFraction = (float)bright / count;
    float darkFraction = (float)dark / count;
    // A drawn Settings icon, light or dark, has a
    // wide spread (grey/dark tile against a near-
    // white gear), a gear's worth of bright pixels
    // — never none, never the whole tile — and a
    // real dark ground. A black square fails the
    // spread and the bright share; a blank white
    // tile fails the bright ceiling and the dark
    // share.
    return p95 - p5 > 0.35f
        && brightFraction >= 0.02f && brightFraction <= 0.70f
        && darkFraction > 0.05f;
}

+ (instancetype)generateIconForBundleURL:(NSURL*)url style:(GeneratedIconStyle)style hasBorder:(BOOL)hasBorder {
    return [UIImage generateIconForBundleURL:url style:style
                                   hasBorder:hasBorder
                          specialIconOptions:2];
}

+ (instancetype)generateIconForBundleURL:(NSURL*)url
                                   style:(GeneratedIconStyle)style
                               hasBorder:(BOOL)hasBorder
                      specialIconOptions:(NSUInteger)specialIconOptions {
    // §63 launch-crash defense: every generation (desktop icons on
    // their serial queue, widget placeholders detached, settings
    // icons) goes through this one lock, and any private-API
    // surprise returns nil for the drawn fallback instead of
    // aborting the launch.
    static NSLock* generationLock;
    static dispatch_once_t lockToken;
    dispatch_once(&lockToken, ^{
        generationLock = [NSLock new];
    });
    [generationLock lock];
    UIImage* result = nil;
    @try {
        result = [self lc_generateIconForBundleURL:url style:style hasBorder:hasBorder specialIconOptions:specialIconOptions];
    } @catch (NSException* exception) {
        result = nil;
    }
    [generationLock unlock];
    return result;
}

+ (instancetype)lc_generateIconForBundleURL:(NSURL*)url
                                   style:(GeneratedIconStyle)style
                               hasBorder:(BOOL)hasBorder
                      specialIconOptions:(NSUInteger)specialIconOptions {
    static dispatch_once_t onceToken;
    static BOOL iconServicesReady = NO;
    dispatch_once(&onceToken, ^{
        iconsNeedToGenerateOriginalIcon = [NSMutableSet new];

        void* handle = dlopen("/System/Library/PrivateFrameworks/IconServices.framework/IconServices", RTLD_LAZY|RTLD_GLOBAL);
        if(!handle) {
            return;
        }

        Class isBundleClass = PrivClass(ISBundleIcon);
        Method originalGetProviderMethod = isBundleClass ? class_getInstanceMethod(isBundleClass, @selector(makeResourceProvider)) : NULL;
        Method fakeGetProviderMethod = class_getInstanceMethod(ISBundleIconFake.class, @selector(makeResourceProvider));
        if(originalGetProviderMethod && fakeGetProviderMethod) {
            class_addMethod(isBundleClass, @selector(makeResourceProviderOrignal), method_getImplementation(originalGetProviderMethod), method_getTypeEncoding(originalGetProviderMethod));
            method_exchangeImplementations(originalGetProviderMethod, fakeGetProviderMethod);
        }

        // stop IFBundle from trying to connect to lsd database
        Method platformMethod = PrivClass(IFBundle) ? class_getInstanceMethod(PrivClass(IFBundle), @selector(platform)) : NULL;
        Method fakePlatformMethod = class_getInstanceMethod(IFBundleFake.class, @selector(platform));
        if(platformMethod && fakePlatformMethod) {
            method_exchangeImplementations(platformMethod, fakePlatformMethod);
        }
        // stop LSBundleIcon from trying to connect to lsd database
        Method recordInitMethod = PrivClass(LSApplicationRecord) ? class_getInstanceMethod(PrivClass(LSApplicationRecord), @selector(initWithURL:allowPlaceholder:error:)) : NULL;
        Method fakeRecordInitMethod = class_getInstanceMethod(LSApplicationRecordFake.class, @selector(initWithURL:allowPlaceholder:error:));
        if(recordInitMethod && fakeRecordInitMethod) {
            method_exchangeImplementations(recordInitMethod, fakeRecordInitMethod);
        }
        iconServicesReady = PrivClass(ISBundleIcon) != nil
            && PrivClass(ISImageDescriptor) != nil
            && PrivClass(ISGenerationRequest) != nil;
    });
    if(!iconServicesReady || !url) {
        return nil;
    }
    
    if(@available(iOS 18.0, *)) {
        
    } else {
        style = 0;
    }
    
    ISBundleIcon* icon = [[PrivClass(ISBundleIcon) alloc] initWithBundleURL:url];
    ISImageDescriptor *descriptor = [PrivClass(ISImageDescriptor) imageDescriptorNamed:@"com.apple.IconServices.ImageDescriptor.HomeScreen"];
    if(!icon || !descriptor) {
        return nil;
    }
    
    ISGenerationRequest* request = [[PrivClass(ISGenerationRequest) alloc] init];
    [request setIcon:(ISConcreteIcon*)icon];
    [request setImageDescriptor:descriptor];
    

    descriptor.ignoreCache = YES;
    descriptor.scale = UIScreen.mainScreen.scale;
    descriptor.variantOptions = 0;

    if (@available(iOS 16.0, *)) {
        // 0 = light mode, 1 = dark mode
        if(style == 1) {
            descriptor.appearance = 1;
        } else {
            descriptor.appearance = 0;
        }
    }
    if (@available(iOS 18.0, *)) {
        if(@available(iOS 18.2, *)) {
            // 0 = normal, 2 = tinted mode, 3 = liquid glass (gray scale)
            descriptor.appearanceVariant = 0;
        }
        descriptor.specialIconOptions = specialIconOptions;
    }
    
    descriptor.drawBorder = hasBorder;
    descriptor.shouldApplyMask = hasBorder;
    
    if(style == Original) {
        [iconsNeedToGenerateOriginalIcon addObject:icon];
    }
    
    IFImage* ifImage = [request generateImageReturningRecordIdentifiers:nil];
    CGImageRef imageRef = [ifImage CGImage];

    if(style == Original) {
        [iconsNeedToGenerateOriginalIcon removeObject:icon];
    }

    // A bundle IconServices cannot resolve (a system
    // app's, from inside the sandbox) yields no image
    // at all; say so plainly instead of wrapping NULL.
    if(!imageRef) {
        return nil;
    }
    return [UIImage imageWithCGImage:imageRef];
}

+ (instancetype)systemAppIconForBundleIdentifier:(NSString*)bundleIdentifier dark:(BOOL)dark {
    // Before iOS 18 there is no dark variant to ask
    // for: the generator forces the light style, and
    // the daemon routes below only ever hand back the
    // light icon, so a dark request gets nothing and
    // the caller's drawn dark stand-in shows instead.
    if(dark) {
        if(@available(iOS 18.0, *)) {
        } else {
            return nil;
        }
    }
    GeneratedIconStyle style = dark ? Dark : Light;

    // Route order, every image content-checked
    // (LCIsUsableIconImage) before it may stand.
    // Generation from the literal system path comes
    // first, border/mask on and no special icon
    // options: that is how the reference draws the
    // device's own Settings icon at runtime, and it
    // is the only route that reliably hands back
    // the current system's artwork. The daemon's
    // icon data and UIKit's lookup used to stand
    // first for light, and both could return an
    // older, black-bordered or monochrome variant
    // that passed the content check, so generation
    // never got its turn and the desktop wore the
    // wrong tile. They stand last now, as fallbacks
    // for where generation yields nothing usable.
    // Nothing usable anywhere returns nil and the
    // caller's drawn artwork shows.
#if !TARGET_OS_SIMULATOR
    if([bundleIdentifier isEqualToString:@"com.apple.Preferences"]) {
        @try {
            NSURL* app = [NSURL fileURLWithPath:@"/Applications/Preferences.app" isDirectory:YES];
            UIImage* image = [UIImage generateIconForBundleURL:app
                                                         style:style
                                                     hasBorder:YES
                                            specialIconOptions:0];
            if(LCIsUsableIconImage(image)) {
                return image;
            }
        } @catch(NSException* exception) {
        }
    }
#endif

    // The daemon-resolved bundle, generated the same
    // way (border/mask on in both appearances, no
    // special options). On current iOS the system
    // apps live in a cryptex mount the sandbox
    // cannot read; IconServices resolves the bundle
    // itself, so no file is read here either way.
    // The proxy is kept for the daemon-data fallback
    // below.
    LSApplicationProxy* proxy = nil;
    @try {
        if(!PrivClass(LSApplicationProxy)) {
            dlopen("/System/Library/PrivateFrameworks/MobileCoreServices.framework/MobileCoreServices", RTLD_LAZY|RTLD_GLOBAL);
        }
        Class proxyClass = PrivClass(LSApplicationProxy);
        if([proxyClass respondsToSelector:@selector(applicationProxyForIdentifier:)]) {
            proxy = [proxyClass applicationProxyForIdentifier:bundleIdentifier];
            NSURL* bundleURL = [proxy respondsToSelector:@selector(bundleURL)]
                ? [proxy bundleURL] : nil;
            if(bundleURL) {
                UIImage* image = [UIImage generateIconForBundleURL:bundleURL
                                                             style:style
                                                         hasBorder:YES
                                                specialIconOptions:0];
                if(LCIsUsableIconImage(image)) {
                    return image;
                }
            }
        }
    } @catch(NSException* exception) {
    }

    // Fallbacks, light only: the daemon's icon data
    // and UIKit's lookup carry no appearance, so
    // neither may answer a dark request. Variant /
    // format 2 is the 60pt Home Screen size.
    if(!dark) {
        @try {
            if([proxy respondsToSelector:@selector(iconDataForVariant:)]) {
                NSData* data = [proxy iconDataForVariant:2];
                UIImage* image = data ? [UIImage imageWithData:data] : nil;
                if(LCIsUsableIconImage(image)) {
                    return image;
                }
            }
        } @catch(NSException* exception) {
        }
        @try {
            if([UIImage respondsToSelector:@selector(_applicationIconImageForBundleIdentifier:format:scale:)]) {
                UIImage* image = [UIImage _applicationIconImageForBundleIdentifier:bundleIdentifier
                                                                             format:2
                                                                              scale:UIScreen.mainScreen.scale];
                if(LCIsUsableIconImage(image)) {
                    return image;
                }
            }
        } @catch(NSException* exception) {
        }
    }
    return nil;
}
@end
