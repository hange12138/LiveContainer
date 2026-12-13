#import <Foundation/Foundation.h>
#import "LCMachOUtils.h"
#import "utils.h"
@import UIKit;

typedef NS_ENUM(NSInteger, Store){
    SideStore = 0,
    AltStore = 1,
    ADP = 2,
    Unknown = -1
};

int dyld_get_program_sdk_version(void);
uint32_t dyld_get_sdk_version(const struct mach_header* mh);

@interface PKZipArchiver : NSObject

- (NSData *)zippedDataForURL:(NSURL *)url;

@end

@interface UIDevice(private)
@property(readonly) NSString* buildVersion;
@end

@interface LCUtils : NSObject

+ (void)validateJITLessSetupWithCompletionHandler:(void (^)(BOOL success, NSError *error))completionHandler;
+ (NSURL *)archiveIPAWithBundleName:(NSString*)newBundleName includingExtraInfoDict:(NSDictionary *)extraInfoDict error:(NSError **)error;
+ (NSData *)certificateData;
+ (void)launchMultitaskGuestApp:(NSString *)displayName completionHandler:(void (^)(NSNumber *pid, NSError *error))completionHandler API_AVAILABLE(ios(16.0));


+ (NSProgress *)signAppBundleWithURL:(NSURL *)path completionHandler:(void (^)(BOOL success, NSError *error))completionHandler;
+ (NSProgress *)signFilesWithURLs:(NSArray<NSURL*>*)urls completionHandler:(void (^)(BOOL success, NSError *error))completionHandler;
+ (NSString*)getCertTeamIdWithKeyData:(NSData*)keyData password:(NSString*)password;
+ (void)validateCertificateWithCompletionHandler:(void(^)(int status, NSDate *expirationDate, NSString *organizationalUnitName, NSString *error))completionHandler;

+ (BOOL)isTXMScriptRequired;
+ (NSString *)base64EncodedUniversalJITScript;

+ (BOOL)isAppGroupAltStoreLike;
+ (Store)store;
+ (NSString *)appUrlScheme;
+ (NSString *)storeInstallURLScheme;
+ (NSString *)getVersionInfo;
+ (NSString *)liveProcessBundleIdentifier;
+ (NSData*)bookmarkForURL:(NSURL*) url;
@end

@interface NSUserDefaults(LiveContainer)
+ (bool)sideStoreExist;
@end

typedef NS_ENUM(NSInteger, GeneratedIconStyle){
    Original = -1,
    Light = 0,
    Dark = 1
};

@interface UIImage(LiveContainer)
+ (instancetype)generateIconForBundleURL:(NSURL*)url style:(GeneratedIconStyle)style hasBorder:(BOOL)hasBorder;
/// Whether an image actually carries icon artwork
/// rather than a blank or black tile: sampled at
/// 32x32, the centre must be opaque and the
/// luminance spread must look like a drawn icon
/// (a real light/dark spread, some bright gear,
/// some dark ground). The one content check every
/// system-icon route and the Swift cache share, so
/// a black square one route hands back is refused
/// everywhere alike. Guest icons are not checked:
/// whatever a guest app ships is its icon.
+ (BOOL)lcHasIconContent:(UIImage*)image NS_SWIFT_NAME(lcHasIconContent(_:));
/// A system app's own Home Screen icon by bundle
/// identifier (the Settings icon, com.apple.Preferences),
/// light or dark. Light asks the daemon's own icon
/// data first, then UIKit's lookup, then IconServices
/// generation from the daemon-resolved bundle URL;
/// dark can only be generated. The literal system
/// path is the last resort either way, and every
/// route's image must pass lcHasIconContent: — a
/// route that hands back a black tile is passed
/// over, not shown. Nil where no route yields a
/// usable icon — for dark before iOS 18 always nil,
/// as the generator forces the light style there
/// and a light icon must not be mislabelled dark.
+ (instancetype)systemAppIconForBundleIdentifier:(NSString*)bundleIdentifier dark:(BOOL)dark;
@end
BOOL saveCGImage(CGImageRef image, NSURL *url);
CGImageRef loadCGImageFromURL(NSURL *url);
NSNumber *LCGetDefaultClassicMode(NSURL *appURL);
