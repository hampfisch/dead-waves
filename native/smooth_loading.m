// The loading picture, animated by macOS itself. While a Mac prepares the graphics the game cannot draw for a minute or
// more, and a picture drawn by the game would stand still. Core Animation runs in another process, so once started it
// glides on whatever the game is doing. One class, SmoothLoading, with one method: tell(json).
// Build: tools/build_native.sh
#import <Cocoa/Cocoa.h>
#import <QuartzCore/QuartzCore.h>
#import <CoreText/CoreText.h>
#include "gdextension_interface.h"

static CGColorRef colour(double r, double g, double b, double a) { return CGColorCreateSRGB(r, g, b, a); }  // a few dozen, kept

@interface DWLoading : NSView
@property(strong) NSDictionary *what;
@property(strong) NSMutableArray<CALayer *> *pictures;
@property(strong) NSMutableDictionary<NSNumber *, id> *decoded;
@property(strong) CATextLayer *status, *percent;
@property(strong) CALayer *bar;
@property double share, u;  // u = view points for one unit of the game's own screen layout
@property CTFontDescriptorRef face;
@end

@implementation DWLoading
- (NSView *)hitTest:(NSPoint)p { return nil; }  // clicks and keys go on to the game
- (BOOL)isFlipped { return YES; }

- (CATextLayer *)text:(NSString *)s size:(double)size colour:(CGColorRef)c at:(CGRect)r wrap:(BOOL)wrap {
	CATextLayer *t = [CATextLayer layer];
	CTFontRef f = _face ? CTFontCreateWithFontDescriptor(_face, size * _u, NULL) : CTFontCreateWithName(CFSTR("Georgia"), size * _u, NULL);
	t.font = f; CFRelease(f);
	t.fontSize = size * _u; t.string = s; t.foregroundColor = c; t.wrapped = wrap;
	t.contentsScale = self.window.backingScaleFactor ?: 2;
	t.frame = CGRectMake(r.origin.x * _u, r.origin.y * _u, r.size.width * _u, r.size.height * _u);
	t.shadowColor = colour(0, 0, 0, 1); t.shadowOpacity = .6; t.shadowRadius = 2; t.shadowOffset = CGSizeMake(1.5, 1.5);
	return t;
}

- (void)give:(CALayer *)l key:(NSString *)key values:(NSArray *)v times:(NSArray *)t long:(double)d from:(double)begin {
	CAKeyframeAnimation *a = [CAKeyframeAnimation animationWithKeyPath:key];
	a.values = v; a.keyTimes = t; a.duration = d; a.repeatCount = HUGE_VALF; a.beginTime = begin; a.fillMode = kCAFillModeBackwards; a.removedOnCompletion = NO;
	[l addAnimation:a forKey:key];
}

// Everything from the start, with page `first` showing now.
- (void)buildFrom:(NSInteger)first {
	CGSize s = self.bounds.size;
	_u = MIN(s.width / 1280., s.height / 800.); double W = s.width / _u, H = s.height / _u;
	CALayer *root = self.layer; root.sublayers = nil; root.masksToBounds = YES; root.backgroundColor = colour(.035, .028, .022, 1);
	NSArray *pages = _what[@"pages"]; NSInteger n = pages.count; _pictures = [NSMutableArray array];
	double each = [_what[@"seconds"] doubleValue], fade = [_what[@"fade"] doubleValue], grow = [_what[@"zoom"] doubleValue], T = each * n, now = CACurrentMediaTime();
	CALayer *under = [CALayer layer], *over = [CALayer layer]; under.frame = over.frame = root.bounds;
	for (NSInteger k = 0; k < n; k++) {
		NSInteger i = (first + k) % n; double begin = now + k * each, F = fade / T, E = each / T; BOOL one = n == 1;
		CALayer *p = [CALayer layer]; p.anchorPoint = CGPointMake(.6, .45); p.frame = root.bounds; p.contentsGravity = kCAGravityResizeAspectFill; p.contents = _decoded[@(i)]; p.name = [@(i) stringValue];
		[_pictures addObject:p]; [under addSublayer:p];
		CATextLayer *title = [self text:pages[i][@"title"] size:40 colour:colour(.96, .74, .30, 1) at:CGRectMake(52, H - 236, W - 104, 56) wrap:NO];
		CATextLayer *words = [self text:pages[i][@"words"] size:25 colour:colour(.95, .91, .82, 1) at:CGRectMake(52, H - 180, W - 104, 90) wrap:YES];
		[over addSublayer:title]; [over addSublayer:words];
		if (one) continue;
		NSArray *in = k ? @[@0, @1, @1, @0, @0] : @[@1, @1, @1, @0, @0], *at = @[@0, @(F), @(E + F * .6), @(E + F * 1.2), @1];
		[self give:p key:@"opacity" values:in times:at long:T from:begin];
		NSArray *tin = k ? @[@0, @1, @1, @0, @0] : @[@1, @1, @1, @0, @0], *tat = @[@0, @(F * .5), @(E - F * .3), @(E), @1];
		[self give:title key:@"opacity" values:tin times:tat long:T from:begin]; [self give:words key:@"opacity" values:tin times:tat long:T from:begin];
		[self give:p key:@"transform.scale" values:@[@1, @(1 + grow * (each + fade * 1.2) / each), @1] times:@[@0, @(E + F * 1.2), @1] long:T from:begin];
		if (k) p.opacity = 1, title.opacity = 1, words.opacity = 1;  // the animation, already running backwards from its start, hides them until their turn
	}
	[root addSublayer:under];
	for (int side = 0; side < 2; side++) {  // dark at the left and along the bottom, where the words are
		CAGradientLayer *g = [CAGradientLayer layer]; g.frame = root.bounds; g.colors = @[(__bridge id)colour(.03, .02, .015, side ? .92 : .86), (__bridge id)colour(.03, .02, .015, 0)];
		g.startPoint = side ? CGPointMake(.5, 1) : CGPointMake(0, .5); g.endPoint = side ? CGPointMake(.5, .45) : CGPointMake(.62, .5); [root addSublayer:g];
	}
	[root addSublayer:over];
	[root addSublayer:[self text:_what[@"name"] size:84 colour:colour(.80, .07, .05, 1) at:CGRectMake(52, 34, W - 104, 112) wrap:NO]];
	[root addSublayer:[self text:_what[@"mission_title"] size:34 colour:colour(.96, .74, .30, 1) at:CGRectMake(52, 150, 600, 48) wrap:NO]];
	[root addSublayer:[self text:_what[@"mission"] size:21 colour:colour(.95, .91, .82, 1) at:CGRectMake(52, 204, 500, 300) wrap:YES]];
	CALayer *rail = [CALayer layer]; rail.frame = CGRectMake(52 * _u, (H - 88) * _u, (W - 104) * _u, 9 * _u); rail.backgroundColor = colour(.16, .10, .06, .8); rail.masksToBounds = YES;
	_bar = [CALayer layer]; _bar.anchorPoint = CGPointZero; _bar.backgroundColor = colour(.72, .07, .04, 1); _bar.position = CGPointZero; _bar.bounds = CGRectMake(0, 0, rail.bounds.size.width * _share, rail.bounds.size.height); [rail addSublayer:_bar];
	CAGradientLayer *gleam = [CAGradientLayer layer]; gleam.startPoint = CGPointMake(0, .5); gleam.endPoint = CGPointMake(1, .5); gleam.colors = @[(__bridge id)colour(1, .7, .4, 0), (__bridge id)colour(1, .7, .4, .55), (__bridge id)colour(1, .7, .4, 0)];
	gleam.frame = CGRectMake(-160 * _u, 0, 160 * _u, rail.bounds.size.height); [rail addSublayer:gleam];  // a gleam running along the bar: something always moves
	CABasicAnimation *run = [CABasicAnimation animationWithKeyPath:@"position.x"]; run.fromValue = @(-80 * _u); run.toValue = @(rail.bounds.size.width + 80 * _u); run.duration = 2.2; run.repeatCount = HUGE_VALF; [gleam addAnimation:run forKey:@"run"];
	[root addSublayer:rail];
	NSString *was = _status ? _status.string : @"";
	_status = [self text:was size:23 colour:colour(.96, .94, .90, 1) at:CGRectMake(52, H - 70, W - 240, 36) wrap:NO]; [root addSublayer:_status];
	_percent = [self text:@"" size:23 colour:colour(.96, .74, .30, 1) at:CGRectMake(W - 180, H - 70, 128, 36) wrap:NO]; _percent.alignmentMode = kCAAlignmentRight; [root addSublayer:_percent];
}

- (void)setFrameSize:(NSSize)s {
	BOOL other = !NSEqualSizes(s, self.frame.size); [super setFrameSize:s];
	if (other && _what) { [CATransaction begin]; [CATransaction setDisableActions:YES]; [self buildFrom:0]; [CATransaction commit]; }
}

// The pictures are unpacked beside the game, the first ones first.
- (void)decode {
	NSArray *pages = _what[@"pages"]; __weak DWLoading *me = self;
	dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
		for (NSInteger i = 0; i < (NSInteger)pages.count; i++) @autoreleasepool {
			NSData *d = [[NSData alloc] initWithBase64EncodedString:pages[i][@"picture"] options:0]; if (!d.length) continue;
			CGImageSourceRef src = CGImageSourceCreateWithData((CFDataRef)d, NULL); if (!src) continue;
			CGImageRef im = CGImageSourceCreateImageAtIndex(src, 0, (CFDictionaryRef)@{(id)kCGImageSourceShouldCacheImmediately: @YES}); CFRelease(src); if (!im) continue;
			id held = (__bridge_transfer id)im; DWLoading *v = me; if (!v) return;
			[CATransaction begin]; [CATransaction setDisableActions:YES];  // from this thread: the main one may be stuck
			@synchronized (v) { v.decoded[@(i)] = held; for (CALayer *p in [v.pictures copy]) if ([p.name integerValue] == i) p.contents = held; }
			[CATransaction commit]; [CATransaction flush];
		}
	});
}
@end

static DWLoading *view = nil;

static void tell(NSDictionary *d) {
	NSString *cmd = d[@"cmd"]; if (getenv("DW_TELL")) { printf("TELL %s\n", [cmd UTF8String]); fflush(stdout); }
	[CATransaction begin]; [CATransaction setDisableActions:YES];
	if ([cmd isEqual:@"show"]) {
		NSView *game = (__bridge NSView *)(void *)(intptr_t)[d[@"view"] longLongValue];
		if (game && !view) {
			view = [[DWLoading alloc] initWithFrame:game.bounds]; view.decoded = [NSMutableDictionary dictionary];
			view.layer = [CALayer layer]; view.wantsLayer = YES; view.layer.geometryFlipped = YES; view.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
			NSData *font = [[NSData alloc] initWithBase64EncodedString:d[@"font"] options:0];
			if (font.length) view.face = CTFontManagerCreateFontDescriptorFromData((CFDataRef)font);
			[game addSubview:view]; view.what = d; [view buildFrom:0]; [view decode];
		}
	} else if ([cmd isEqual:@"page"] && view) {
		@synchronized (view) { [view buildFrom:[d[@"page"] integerValue]]; }
	} else if ([cmd isEqual:@"progress"] && view) {
		view.share = [d[@"share"] doubleValue]; double secs = [d[@"seconds"] doubleValue];
		if (d[@"text"]) view.status.string = d[@"text"];
		view.percent.string = secs > 5 ? @"" : [NSString stringWithFormat:@"%.0f %%", view.share * 100];
		CGRect to = CGRectMake(0, 0, view.bar.superlayer.bounds.size.width * view.share, view.bar.bounds.size.height);
		CABasicAnimation *a = [CABasicAnimation animationWithKeyPath:@"bounds"]; CALayer *shown = view.bar.presentationLayer ?: view.bar;
		a.fromValue = [NSValue valueWithRect:shown.bounds]; a.toValue = [NSValue valueWithRect:to]; a.duration = secs; a.timingFunction = [CAMediaTimingFunction functionWithName:secs > 5 ? kCAMediaTimingFunctionEaseOut : kCAMediaTimingFunctionLinear];
		view.bar.bounds = to; [view.bar addAnimation:a forKey:@"grow"];
	} else if ([cmd isEqual:@"film"] && view) {  // tests only: the state of the animation every second, from another thread, to see that it moves while the game stands still
		NSString *folder = d[@"folder"]; DWLoading *v = view;
		dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{ for (int i = 0; view == v && i < 150; i++) @autoreleasepool {
			[CATransaction flush]; CGSize z = v.layer.bounds.size;
			NSBitmapImageRep *r = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL pixelsWide:z.width pixelsHigh:z.height bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO colorSpaceName:NSDeviceRGBColorSpace bytesPerRow:0 bitsPerPixel:0];
			CGContextRef c = [NSGraphicsContext graphicsContextWithBitmapImageRep:r].CGContext; CGContextTranslateCTM(c, 0, z.height); CGContextScaleCTM(c, 1, -1);
			CALayer *top = v.pictures.firstObject; printf("FILM %d bar %.0f of %.0f, picture scale %.4f, says %s\n", i, v.bar.presentationLayer.bounds.size.width, v.bar.bounds.size.width, [[top.presentationLayer valueForKeyPath:@"transform.scale.x"] doubleValue], [[v.status.string description] UTF8String]); fflush(stdout);
			@synchronized (v) { [(v.layer.presentationLayer ?: v.layer) renderInContext:c]; }
			[[r representationUsingType:NSBitmapImageFileTypeJPEG properties:@{NSImageCompressionFactor: @.8}] writeToFile:[NSString stringWithFormat:@"%@/film_%03d.jpg", folder, i] atomically:NO];
			usleep(1000000); } });
	} else if ([cmd isEqual:@"hide"] && view) {
		DWLoading *v = view; view = nil; CABasicAnimation *a = [CABasicAnimation animationWithKeyPath:@"opacity"]; a.fromValue = @1; a.toValue = @0; a.duration = [d[@"seconds"] doubleValue]; v.layer.opacity = 0; [v.layer addAnimation:a forKey:@"bye"];
		dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(a.duration * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [v removeFromSuperview]; v.what = nil; [v.decoded removeAllObjects]; [v.pictures removeAllObjects]; v.layer.sublayers = nil; });
	}
	[CATransaction commit]; [CATransaction flush];
}

// ---------------------------------------------------------------- the thin layer Godot talks to
static GDExtensionClassLibraryPtr lib;
static GDExtensionInterfaceStringNameNewWithLatin1Chars name_new; static GDExtensionInterfaceStringNewWithUtf8Chars string_new; static GDExtensionInterfaceStringToUtf8Chars to_utf8;
static GDExtensionInterfaceClassdbConstructObject2 construct; static GDExtensionInterfaceObjectSetInstance set_instance; static GDExtensionInterfaceClassdbRegisterExtensionClass6 reg_class; static GDExtensionInterfaceClassdbRegisterExtensionClassMethod reg_method;
static GDExtensionTypeFromVariantConstructorFunc string_from_variant; static GDExtensionPtrDestructor string_free;
static uint64_t N_class, N_parent, N_tell, N_arg, N_none, S_none;

static void heard(GDExtensionConstStringPtr s) {
	@autoreleasepool {
		GDExtensionInt n = to_utf8(s, NULL, 0); NSMutableData *d = [NSMutableData dataWithLength:n]; to_utf8(s, d.mutableBytes, n);
		NSDictionary *o = [NSJSONSerialization JSONObjectWithData:d options:0 error:NULL]; if ([o isKindOfClass:NSDictionary.class]) tell(o);
	}
}
static void by_call(void *u, GDExtensionClassInstancePtr i, const GDExtensionConstVariantPtr *a, GDExtensionInt n, GDExtensionVariantPtr r, GDExtensionCallError *e) {
	if (n != 1) { e->error = GDEXTENSION_CALL_ERROR_TOO_FEW_ARGUMENTS; e->expected = 1; return; }
	uint64_t s = 0; string_from_variant(&s, (GDExtensionVariantPtr)a[0]); heard(&s); string_free(&s); e->error = GDEXTENSION_CALL_OK;
}
static void by_ptr(void *u, GDExtensionClassInstancePtr i, const GDExtensionConstTypePtr *a, GDExtensionTypePtr r) { heard(a[0]); }
static GDExtensionObjectPtr make(void *u, GDExtensionBool post) { GDExtensionObjectPtr o = construct(&N_parent); set_instance(o, &N_class, (GDExtensionClassInstancePtr)&lib); return o; }
static void gone(void *u, GDExtensionClassInstancePtr i) {}

static void up(void *u, GDExtensionInitializationLevel l) {
	if (l != GDEXTENSION_INITIALIZATION_SCENE) return;
	name_new(&N_class, "SmoothLoading", 1); name_new(&N_parent, "Object", 1); name_new(&N_tell, "tell", 1); name_new(&N_arg, "json", 1); name_new(&N_none, "", 1); string_new(&S_none, "");
	GDExtensionClassCreationInfo6 c = {0}; c.is_exposed = 1; c.create_instance_func = (void *)make; c.free_instance_func = gone; reg_class(lib, &N_class, &N_parent, &c);
	GDExtensionPropertyInfo p = {GDEXTENSION_VARIANT_TYPE_STRING, &N_arg, &N_none, 0, &S_none, 6}; GDExtensionClassMethodArgumentMetadata m = GDEXTENSION_METHOD_ARGUMENT_METADATA_NONE;
	GDExtensionClassMethodInfo t = {0}; t.name = &N_tell; t.call_func = by_call; t.ptrcall_func = by_ptr; t.method_flags = GDEXTENSION_METHOD_FLAGS_DEFAULT; t.argument_count = 1; t.arguments_info = &p; t.arguments_metadata = &m; reg_method(lib, &N_class, &t);
}
static void down(void *u, GDExtensionInitializationLevel l) {}

__attribute__((visibility("default"))) GDExtensionBool smooth_loading_init(GDExtensionInterfaceGetProcAddress get, GDExtensionClassLibraryPtr l, GDExtensionInitialization *i) {
	lib = l; name_new = (void *)get("string_name_new_with_latin1_chars"); string_new = (void *)get("string_new_with_utf8_chars"); to_utf8 = (void *)get("string_to_utf8_chars"); construct = (void *)get("classdb_construct_object2"); set_instance = (void *)get("object_set_instance");
	reg_class = (void *)get("classdb_register_extension_class6"); reg_method = (void *)get("classdb_register_extension_class_method");
	string_from_variant = ((GDExtensionInterfaceGetVariantToTypeConstructor)get("get_variant_to_type_constructor"))(GDEXTENSION_VARIANT_TYPE_STRING);
	string_free = ((GDExtensionInterfaceVariantGetPtrDestructor)get("variant_get_ptr_destructor"))(GDEXTENSION_VARIANT_TYPE_STRING);
	if (!reg_class || !construct) return 0;
	i->minimum_initialization_level = GDEXTENSION_INITIALIZATION_SCENE; i->initialize = up; i->deinitialize = down; return 1;
}
