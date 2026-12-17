#import "CRARParserGuard.h"
#import "XADArchiveParser.h"
#import "XADRARParser.h"
#import "XADRAR5Parser.h"
// Track explicit next-volume markers even when every file in the available
// volumes is complete. XADMaster's split-file checks alone cannot detect this.
@interface CZRAR4Parser : XADRARParser
@property BOOL expectsNextVolume;
@end
@implementation CZRAR4Parser
-(RARBlock)readBlockHeader {
    RARBlock b=[super readBlockHeader];
    if(b.type==0x73) self.expectsNextVolume=NO;
    if(b.type==0x7b) self.expectsNextVolume=(b.flags&1)!=0;
    return b;
}
-(void)parse {
    self.expectsNextVolume=NO;
    @try { [super parse]; }
    @catch(NSException *e) { if(self.expectsNextVolume) [XADException raiseExceptionWithXADError:1001]; @throw; }
    if(self.expectsNextVolume) [XADException raiseExceptionWithXADError:1001];
}
@end
static uint64_t CZReadVInt(CSHandle *handle) {
    uint64_t value=0;
    for(int i=0;i<10;i++) {
        uint8_t byte=[handle readUInt8];
        if(i==9 && byte>1) [XADException raiseIllegalDataException];
        value|=(uint64_t)(byte&127)<<(7*i);
        if(!(byte&128)) return value;
    }
    [XADException raiseIllegalDataException];return 0;
}
@interface CZRAR5Parser : XADRAR5Parser
@property BOOL expectsNextVolume;
@property uint64_t expectedVolume;
@end
@implementation CZRAR5Parser
-(RAR5Block)readBlockHeader {
    RAR5Block b=[super readBlockHeader];
    if(b.type==RAR5HeaderTypeMain) {
        off_t offset=[b.fh offsetInFile];
        uint64_t flags=CZReadVInt(b.fh), number=(flags&2) ? CZReadVInt(b.fh):0;
        [b.fh seekToFileOffset:offset];
        if(number!=self.expectedVolume) [XADException raiseExceptionWithXADError:1001];
        self.expectedVolume++;self.expectsNextVolume=NO;
    }
    if(b.type==RAR5HeaderTypeEncryption) self.expectsNextVolume=NO;
    if(b.type==RAR5HeaderTypeEnd) {
        off_t offset=[b.fh offsetInFile]; uint64_t flags=CZReadVInt(b.fh);
        [b.fh seekToFileOffset:offset]; self.expectsNextVolume=(flags&1)!=0;
    }
    return b;
}
-(void)parse {
    self.expectsNextVolume=NO;self.expectedVolume=0;
    @try { [super parse]; }
    @catch(NSException *e) { if(self.expectsNextVolume) [XADException raiseExceptionWithXADError:1001]; @throw; }
    if(self.expectsNextVolume) [XADException raiseExceptionWithXADError:1001];
}
@end
// Let XADMaster construct the guarded subclasses normally, preserving its
// handle, encryption and multivolume initialization. No runtime swizzling.
@interface CZRARFactory : XADArchiveParser
@end
@implementation CZRARFactory
+(Class)archiveParserClassForHandle:(CSHandle*)handle firstBytes:(NSData*)header resourceFork:(XADResourceFork*)fork name:(NSString*)name propertiesToAdd:(NSMutableDictionary*)props {
    Class c=[super archiveParserClassForHandle:handle firstBytes:header resourceFork:fork name:name propertiesToAdd:props];
    if(c==[XADRARParser class]) return [CZRAR4Parser class];
    if(c==[XADRAR5Parser class]) return [CZRAR5Parser class];
    return c;
}
@end


Class cz_rar_factory_class(void) { return [CZRARFactory class]; }
