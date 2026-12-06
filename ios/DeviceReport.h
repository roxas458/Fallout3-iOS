#pragma once
#import <Foundation/Foundation.h>
// Write/read/delete an original fixture in the provided sandbox directory.
NSDictionary *FO3StorageCheck(NSString *directory);
// Export only diagnostic values; caller presents the native share sheet.
NSURL *FO3ExportDeviceReport(NSDictionary *report,NSError **error);
