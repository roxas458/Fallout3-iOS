#import "GameEnvironment.h"
#include <string.h>
static NSString *fold(NSString *s){return [s.precomposedStringWithCanonicalMapping lowercaseStringWithLocale:[NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"]];}
static BOOL regular(NSURL *url){
    if(!url)return NO;
    NSDictionary *v=[url resourceValuesForKeys:@[NSURLIsRegularFileKey,NSURLIsSymbolicLinkKey] error:NULL];
    return [v[NSURLIsRegularFileKey] boolValue]&&![v[NSURLIsSymbolicLinkKey] boolValue];
}
static BOOL magic(NSURL *url,const char *prefix){
    if(!regular(url))return NO;
    NSFileHandle *h=[NSFileHandle fileHandleForReadingFromURL:url error:NULL];if(!h)return NO;
    NSData *d=[h readDataUpToLength:4 error:NULL];[h closeFile];
    return d.length==4&&!memcmp(d.bytes,prefix,4);
}
static NSData *smallFile(NSURL *url){
    if(!regular(url))return nil;
    NSNumber *size=nil;if(![url getResourceValue:&size forKey:NSURLFileSizeKey error:NULL]||size.unsignedLongLongValue>2*1024*1024)return nil;
    return [NSData dataWithContentsOfURL:url options:0 error:NULL];
}
static BOOL seed(NSData *data,NSURL *target){
    if([NSFileManager.defaultManager fileExistsAtPath:target.path])return regular(target);
    return data&&[data writeToURL:target options:NSDataWritingWithoutOverwriting error:NULL];
}
NSDictionary *FO3PrepareEnvironment(NSDictionary<NSString *,NSString *> *env){
    NSMutableArray *errors=[NSMutableArray array],*warnings=[NSMutableArray array],*dlc=[NSMutableArray array],*missing=[NSMutableArray array];
    NSMutableDictionary *report=[@{@"errors":errors,@"warnings":warnings,@"availableDLCMasters":dlc,@"missingConfiguredArchives":missing,@"ready":@NO,@"headerChecksOnly":@YES} mutableCopy];
    for(NSString *key in @[@"FNV_ROOT",@"FNV_USER_DIR",@"FNV_PROFILE_INI_DIR",@"FNV_SAVES_DIR"]){
        if(![env[key] hasPrefix:@"/"]){[errors addObject:@"Missing absolute runtime directory"];return report;}
    }
    NSFileManager *fm=NSFileManager.defaultManager;
    NSURL *root=[NSURL fileURLWithPath:env[@"FNV_ROOT"] isDirectory:YES],*data=[root URLByAppendingPathComponent:@"Data" isDirectory:YES];
    NSURL *profile=[NSURL fileURLWithPath:env[@"FNV_PROFILE_INI_DIR"] isDirectory:YES];
    NSURL *saves=[NSURL fileURLWithPath:env[@"FNV_SAVES_DIR"] isDirectory:YES];
    NSURL *local=[[NSURL fileURLWithPath:env[@"FNV_USER_DIR"] isDirectory:YES] URLByAppendingPathComponent:@"LocalAppData/Fallout3" isDirectory:YES];
    NSArray *items=[fm contentsOfDirectoryAtURL:data includingPropertiesForKeys:nil options:0 error:NULL];
    if(!items){[errors addObject:@"Data folder unavailable"];return report;}
    NSMutableDictionary<NSString *,NSURL *> *files=[NSMutableDictionary dictionary];
    NSUInteger archives=0,plugins=0;
    for(NSURL *url in items){
        NSString *name=fold(url.lastPathComponent),*ext=fold(url.pathExtension);
        if(![@[@"bsa",@"esm",@"esp"] containsObject:ext])continue;
        if(files[name]){[errors addObject:[@"Ambiguous resource: " stringByAppendingString:url.lastPathComponent]];continue;}
        files[name]=url;
        if([ext isEqualToString:@"bsa"]){if(magic(url,"BSA\0"))archives++;else [errors addObject:[@"Invalid BSA header: " stringByAppendingString:url.lastPathComponent]];}
        else {if(magic(url,"TES4"))plugins++;else [errors addObject:[@"Invalid plugin header: " stringByAppendingString:url.lastPathComponent]];}
    }
    report[@"archives"]=@(archives);report[@"plugins"]=@(plugins);
    if(!magic(files[@"fallout3.esm"],"TES4"))[errors addObject:@"Fallout3.esm missing or invalid"];
    if(!archives)[errors addObject:@"No valid BSA headers"];
    for(NSString *stem in @[@"Anchorage",@"ThePitt",@"BrokenSteel",@"PointLookout",@"Zeta"]){
        if(magic(files[fold([stem stringByAppendingPathExtension:@"esm"])],"TES4"))[dlc addObject:stem];
    }
    NSData *original=smallFile([root URLByAppendingPathComponent:@"Fallout_default.ini"]);
    NSURL *ini=[profile URLByAppendingPathComponent:@"Fallout.ini"];
    NSData *config=smallFile(ini)?:original;
    if(!config.length){[errors addObject:@"Fallout_default.ini or existing Fallout.ini is required"];return report;}
    NSString *text=[[NSString alloc] initWithData:config encoding:NSUTF8StringEncoding];
    if(!text)text=[[NSString alloc] initWithData:config encoding:NSWindowsCP1252StringEncoding];
    if(!text){[errors addObject:@"Cannot decode INI"];return report;}
    BOOL archiveSection=NO;
    NSUInteger configured=0;
    for(NSString *line in [text componentsSeparatedByCharactersInSet:NSCharacterSet.newlineCharacterSet]){
        NSString *trim=[line stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
        if([trim hasPrefix:@"["])archiveSection=[fold(trim) isEqualToString:@"[archive]"];
        if(!archiveSection||[trim hasPrefix:@";"])continue;
        NSRange eq=[trim rangeOfString:@"="];if(eq.location==NSNotFound)continue;
        NSString *key=fold([[trim substringToIndex:eq.location] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet]);
        if(![key isEqualToString:@"sarchivelist"]&&![key isEqualToString:@"sarchivelist2"])continue;
        for(NSString *part in [[trim substringFromIndex:eq.location+1] componentsSeparatedByString:@","]){
            NSString *name=[part stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
            if(!name.length)continue;
            configured++;
            if(!magic(files[fold(name)],"BSA\0")&&![missing containsObject:name])[missing addObject:name];
        }
    }
    report[@"configuredArchives"]=@(configured);
    if(!configured)[warnings addObject:@"No archive list found in INI"];
    if(missing.count)[errors addObject:@"Configured BSA archives missing or invalid"];
    if(errors.count)return report;
    for(NSURL *dir in @[profile,saves,local]){
        if(![fm createDirectoryAtURL:dir withIntermediateDirectories:YES attributes:nil error:NULL]){
            [errors addObject:@"Cannot create profile directory"];return report;
        }
    }
    NSURL *prefs=[profile URLByAppendingPathComponent:@"FalloutPrefs.ini"];
    NSURL *pluginList=[local URLByAppendingPathComponent:@"plugins.txt"];
    BOOL existing=[fm fileExistsAtPath:pluginList.path];
    // Do not guess mod load order; base game only for a newly created profile.
    NSData *base=[@"Fallout3.esm\r\n" dataUsingEncoding:NSASCIIStringEncoding];
    if(!seed(config,ini)||!seed(original?:config,prefs)||!seed(base,pluginList)){
        [errors addObject:@"Cannot initialize profile files"];return report;
    }
    if(existing&&!smallFile(pluginList)){[errors addObject:@"Existing plugins.txt is unreadable or oversized"];return report;}
    if(existing){
        NSData *bytes=smallFile(pluginList);
        NSString *list=[[NSString alloc] initWithData:bytes encoding:NSUTF8StringEncoding]?:[[NSString alloc] initWithData:bytes encoding:NSWindowsCP1252StringEncoding];
        if(!list){[errors addObject:@"Cannot decode plugins.txt"];return report;}
        for(NSString *line in [list componentsSeparatedByCharactersInSet:NSCharacterSet.newlineCharacterSet]){
            NSString *name=[line stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
            if(!name.length||[name hasPrefix:@"#"]||[name hasPrefix:@";"])continue;
            if([name hasPrefix:@"*"])name=[name substringFromIndex:1];
            if(!magic(files[fold(name)],"TES4"))[errors addObject:[@"Listed plugin missing or invalid: " stringByAppendingString:name]];
        }
    }
    report[@"pluginListPreserved"]=@(existing);
    NSArray *movies=[fm contentsOfDirectoryAtURL:[root URLByAppendingPathComponent:@"NativeMedia" isDirectory:YES] includingPropertiesForKeys:nil options:0 error:NULL];
    NSUInteger caches=0;
    for(NSURL *url in movies)if([fold(url.pathExtension) isEqualToString:@"mp4"]&&regular(url))caches++;
    report[@"localMovieCaches"]=@(caches);
    if(!caches)[warnings addObject:@"No local MP4 cache: original Bink movies may not play"];
    report[@"ready"]=@(errors.count==0);
    return report;
}
