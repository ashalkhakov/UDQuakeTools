#import "UDPK4Codec.h"

@implementation UDPK4Codec

- (NSString *)formatIdentifier {
    return @"com.udquake.pk4";
}

- (NSString *)displayName {
    return @"Doom 3 / Quake 4 PK4 Archive";
}

- (NSString *)fileExtension {
    return @"pk4";
}

- (NSArray<NSString *> *)typeNames {
    return @[ self.formatIdentifier, self.displayName, @"Doom 3 PK4 Archive" ];
}

- (NSString *)gameTag {
    return @"doom3";
}

@end
