#ifndef CROSSZIP_RAR_GUARD_H
#define CROSSZIP_RAR_GUARD_H
#include <objc/objc.h>
// Compiled without ARC to match the ownership/ABI of XADMaster's C header
// structs containing unretained Objective-C handles. The public C bridge
// and the rest of the app keep ARC enabled.
Class cz_rar_factory_class(void);
#endif
