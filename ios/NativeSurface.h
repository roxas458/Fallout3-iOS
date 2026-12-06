#pragma once
#import <QuartzCore/CAMetalLayer.h>
// Configure on the UIKit main thread before the guest thread begins.
void fo3_install_surface(CAMetalLayer *surface);
void fo3_surface_active(BOOL active);
