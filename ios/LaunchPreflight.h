#pragma once
#import <Foundation/Foundation.h>
// Read-only preflight of imported game data; does not execute the game.
NSString *FO3LaunchPreflight(NSDictionary<NSString *,NSString *> *environment);
