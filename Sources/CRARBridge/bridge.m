#import "CRARBridge.h"
#import <Foundation/Foundation.h>
#import "XADArchiveParser.h"
#import "XADPath.h"
#import "CRARParserGuard.h"

#import "Checksums.h"
#import <unistd.h>
#import <errno.h>

@interface CZRAR : NSObject
@property XADArchiveParser *parser;
@property NSMutableArray *entries;
@property NSMutableArray *names;
@property cz_rar_callback callback;
@property void *context;
@property BOOL neededPassword;
@end
@implementation CZRAR
-(void)archiveParser:(XADArchiveParser*)parser foundEntryWithDictionary:(NSDictionary*)entry {
    [self.entries addObject:entry];
    XADPath *path=entry[XADFileNameKey];
    if(!path || ![path canDecodeWithEncodingName:[path encodingName]]) [XADException raiseExceptionWithXADError:XADEncodingError];
    if([path isAbsolute]) [XADException raiseExceptionWithXADError:XADEncodingError];
    // Preserve original components; never use XAD's sanitization or canonicalization.
    NSString *name=[[path pathComponents] componentsJoinedByString:@"/"];
    unichar zero=0;
    if([name rangeOfString:[NSString stringWithCharacters:&zero length:1]].location!=NSNotFound) [XADException raiseExceptionWithXADError:XADEncodingError];
    [self.names addObject:name ?: @""];
}
-(BOOL)archiveParsingShouldStop:(XADArchiveParser*)parser { return self.callback && self.callback(self.context,0); }
-(void)archiveParserNeedsPassword:(XADArchiveParser*)parser { self.neededPassword=YES; [XADException raisePasswordException]; }
@end
static BOOL CZVolumesAreConsecutive(NSArray<NSString*> *volumes) {
    if(volumes.count<2) return YES;
    NSString *secondExtension=[volumes[1].pathExtension lowercaseString];
    NSRegularExpression *old=[NSRegularExpression regularExpressionWithPattern:@"^([r-z])([0-9]{2})$" options:0 error:NULL];
    if([old firstMatchInString:secondExtension options:0 range:NSMakeRange(0,secondExtension.length)]) {
        if(![[volumes[0].pathExtension lowercaseString] isEqual:@"rar"]) return NO;
        for(NSUInteger i=1;i<volumes.count;i++) {
            NSString *ext=[volumes[i].pathExtension lowercaseString];
            NSTextCheckingResult *m=[old firstMatchInString:ext options:0 range:NSMakeRange(0,ext.length)];
            if(!m) return NO;
            NSUInteger number=([ext characterAtIndex:0]-'r')*100+[[ext substringWithRange:[m rangeAtIndex:2]] integerValue];
            if(number!=i-1) return NO;
        }
        return YES;
    }
    NSRegularExpression *pattern=[NSRegularExpression regularExpressionWithPattern:@"^(.*[^0-9])([0-9]+)(.*)\\.rar$" options:NSRegularExpressionCaseInsensitive error:NULL];
    for(NSUInteger i=0;i<volumes.count;i++) {
        NSString *name=volumes[i].lastPathComponent;
        NSTextCheckingResult *m=[pattern firstMatchInString:name options:0 range:NSMakeRange(0,name.length)];
        if(!m || [[name substringWithRange:[m rangeAtIndex:2]] longLongValue]!=(long long)i+1) return NO;
    }
    return YES;
}
static CZRAR *object(void *p) { return (__bridge CZRAR*)p; }
void *cz_rar_open(const char *path,const char *password,cz_rar_callback callback,void *context,int *error) {
    @autoreleasepool { @try {
        CZRAR *a=[CZRAR new]; a.entries=[NSMutableArray new]; a.names=[NSMutableArray new]; a.callback=callback;a.context=context;
        XADError e=0; a.parser=[cz_rar_factory_class() archiveParserForPath:@(path) error:&e];
        if(!a.parser) { *error=e ?: XADFiletypeError; return NULL; }
        if(![NSStringFromClass([a.parser class]) isEqual:@"CZRAR4Parser"] && ![NSStringFromClass([a.parser class]) isEqual:@"CZRAR5Parser"]) { *error=XADFiletypeError;return NULL; }
        if(!CZVolumesAreConsecutive([a.parser allFilenames])) { *error=1001;return NULL; }
        if(password && password[0]) [a.parser setPassword:@(password)];
        [a.parser setDelegate:a]; e=[a.parser parseWithoutExceptions];
        if(e) { *error=e; return NULL; }
        if([a.parser.properties[XADVolumeScanningFailedKey] boolValue]) { *error=1001;return NULL; }
        for(NSDictionary*d in a.entries) if([d[XADIsCorruptedKey] boolValue]) { *error=1001;return NULL; }
        *error=0; return (__bridge_retained void*)a;
    } @catch(NSException *ex) { *error=[XADException parseException:ex]; return NULL; } }
}
void cz_rar_close(void *a) { if(a) { CZRAR *o=(__bridge_transfer CZRAR*)a; [o.parser setDelegate:nil]; [o.parser setPassword:nil]; } }
size_t cz_rar_count(void *a) { return object(a).entries.count; }
const char *cz_rar_name(void *a,size_t i) { return [object(a).names[i] UTF8String]; }
uint64_t cz_rar_size(void *a,size_t i) { return [object(a).entries[i][XADFileSizeKey] unsignedLongLongValue]; }
double cz_rar_mtime(void *a,size_t i) { return [object(a).entries[i][XADLastModificationDateKey] timeIntervalSince1970]; }
int cz_rar_kind(void *a,size_t i) {
    NSDictionary*d=object(a).entries[i];
    for(NSString*k in @[XADIsLinkKey,XADIsHardLinkKey,XADIsCharacterDeviceKey,XADIsBlockDeviceKey,XADIsFIFOKey,XADIsResourceForkKey]) if([d[k] boolValue]) return 2;
    NSNumber *mode=d[XADPosixPermissionsKey]; unsigned int type=[mode unsignedIntValue]&0170000;
    if(type && type!=0100000 && type!=0040000) return 2;
    return [d[XADIsDirectoryKey] boolValue] ? 1:0;
}
int cz_rar_extract(void *a,size_t i,int fd,cz_rar_callback callback,void *context) {
    @autoreleasepool { @try {
        CZRAR*o=object(a);NSDictionary*d=o.entries[i];
        CSHandle*h=[o.parser handleForEntryWithDictionary:d wantChecksum:YES];
        if(!h) return XADNotSupportedError;
        uint8_t buffer[262144]; uint64_t total=0;
        for(;;) {
            if(callback && callback(context,0)) return XADBreakError;
            int n=[h readAtMost:sizeof(buffer) toBuffer:buffer]; if(n<=0) break;
            if(UINT64_MAX-total < (uint64_t)n) return XADIllegalDataError;
            total+=n;
            if(total>cz_rar_size(a,i)) return XADIllegalDataError;
            int offset=0;
            while(offset<n) { ssize_t wrote=write(fd,buffer+offset,n-offset); if(wrote<0 && errno==EINTR) continue; if(wrote<=0) return XADOutputError; offset+=wrote; }
            if(callback && callback(context,n)) return XADBreakError;
        }
        if(total!=cz_rar_size(a,i)) return XADInputError;
        if([h hasChecksum] && ![h isChecksumCorrect]) return [d[XADIsEncryptedKey] boolValue] ? XADPasswordError:XADChecksumError;
        return XADNoError;
    } @catch(NSException*ex) { return [XADException parseException:ex]; } }
}
