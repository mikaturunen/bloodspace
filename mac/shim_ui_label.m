// Draws the menu bar item. The measures are those of MenuBarLabel.swift, which draws at double size.
#import "shim_ui.h"

static const CGFloat kSpacing = 6, kItemSize = 40, kBorder = 3, kRadius = 6;

BSStyle const BSStyleMonospacedText = @"monospacedText";
BSStyle const BSStyleSystemText = @"systemText";
BSStyle const BSStyleSquares = @"squares";
BSStyle const BSStyleI3 = @"i3";
BSStyle const BSStyleI3Ordered = @"i3Ordered";

NSArray<BSStyle> *bs_ui_styles(void) {
  return @[ BSStyleMonospacedText, BSStyleSystemText, BSStyleSquares, BSStyleI3, BSStyleI3Ordered ];
}

BSStyle bs_ui_current_style(void) {
  NSString *stored = [NSUserDefaults.standardUserDefaults stringForKey:@"displayStyle"];
  return stored && [bs_ui_styles() containsObject:stored] ? stored : BSStyleMonospacedText;
}

// One thing in the row.
@interface BSPiece : NSObject
@property NSSize size;
@property CGFloat alpha;
@property BOOL emoji;
@property(copy) void (^draw)(NSRect rect, NSColor *color);
@end
@implementation BSPiece
@end

static BSPiece *piece(NSSize size, void (^draw)(NSRect, NSColor *)) {
  BSPiece *p = [BSPiece new];
  p.size = size;
  p.alpha = 1;
  p.draw = draw;
  return p;
}

static BOOL contains_emoji(NSString *text) {
  return [text rangeOfString:@"\\p{Emoji_Presentation}" options:NSRegularExpressionSearch].location != NSNotFound;
}

static NSFont *large_title(BOOL monospaced, BOOL bold) {
  CGFloat size = [NSFont preferredFontForTextStyle:NSFontTextStyleLargeTitle options:@{}].pointSize;
  NSFontWeight weight = bold ? NSFontWeightBold : NSFontWeightRegular;
  return monospaced ? [NSFont monospacedSystemFontOfSize:size weight:weight] : [NSFont systemFontOfSize:size weight:weight];
}

static NSSize text_size(NSString *text, NSFont *font) {
  NSSize size = [text sizeWithAttributes:@{NSFontAttributeName : font}];
  return NSMakeSize(ceil(size.width), ceil(size.height));
}

static void draw_text(NSString *text, NSFont *font, NSColor *color, NSRect rect) {
  NSSize size = text_size(text, font);
  NSPoint at = NSMakePoint(NSMidX(rect) - size.width / 2, NSMidY(rect) - size.height / 2);
  [text drawAtPoint:at withAttributes:@{NSFontAttributeName : font, NSForegroundColorAttributeName : color}];
}

static BSPiece *text_piece(NSString *text, NSFont *font) {
  BSPiece *p = piece(text_size(text, font), ^(NSRect rect, NSColor *color) { draw_text(text, font, color, rect); });
  p.emoji = contains_emoji(text);
  return p;
}

// Nil if the system has no such symbol.
static BSPiece *symbol_piece(NSString *name) {
  NSImage *symbol = [NSImage imageWithSystemSymbolName:name accessibilityDescription:nil];
  symbol = [symbol imageWithSymbolConfiguration:[NSImageSymbolConfiguration configurationWithPointSize:kItemSize
                                                                                                weight:NSFontWeightRegular]];
  if (!symbol) return nil;
  return piece(NSMakeSize(kItemSize, kItemSize), ^(NSRect rect, NSColor *color) {
    CGFloat scale = MIN(rect.size.width / symbol.size.width, rect.size.height / symbol.size.height);
    NSSize size = NSMakeSize(symbol.size.width * scale, symbol.size.height * scale);
    [symbol drawInRect:NSMakeRect(NSMidX(rect) - size.width / 2, NSMidY(rect) - size.height / 2, size.width, size.height)];
    [color set];
    NSRectFillUsingOperation(rect, NSCompositingOperationSourceIn);
  });
}

// The name in a box: filled with the text cut out if active, else outlined.
static BSPiece *box_piece(NSString *name, BOOL active) {
  NSFont *font = large_title(NO, YES);
  NSSize size = NSMakeSize(text_size(name, font).width + kBorder * 4, kItemSize);
  return piece(size, ^(NSRect rect, NSColor *color) {
    [color set];
    if (active) {
      [[NSBezierPath bezierPathWithRoundedRect:rect xRadius:kRadius yRadius:kRadius] fill];
      CGContextSetBlendMode(NSGraphicsContext.currentContext.CGContext, kCGBlendModeDestinationOut);
      draw_text(name, font, NSColor.blackColor, rect);
    } else {
      CGFloat radius = kRadius - kBorder / 2;
      NSBezierPath *border = [NSBezierPath bezierPathWithRoundedRect:NSInsetRect(rect, kBorder / 2, kBorder / 2)
                                                             xRadius:radius
                                                             yRadius:radius];
      border.lineWidth = kBorder;
      [border stroke];
      draw_text(name, font, color, rect);
    }
  });
}

static BSPiece *with_fullscreen_border(BSPiece *inner) {
  NSSize size = NSMakeSize(inner.size.width + 8, inner.size.height + 8);
  BSPiece *p = piece(size, ^(NSRect rect, NSColor *color) {
    [NSGraphicsContext saveGraphicsState];
    inner.draw(NSInsetRect(rect, 4, 4), color);
    [NSGraphicsContext restoreGraphicsState];
    [color set];
    NSBezierPath *border = [NSBezierPath bezierPathWithRoundedRect:NSInsetRect(rect, 1, 1) xRadius:kRadius - 1 yRadius:kRadius - 1];
    border.lineWidth = 2;
    border.lineCapStyle = NSLineCapStyleSquare;
    [border setLineDash:(CGFloat[]){10, 5} count:2 phase:3];
    [border stroke];
  });
  p.emoji = inner.emoji;
  return p;
}

// Upstream parses the name with Swift's Int(), so "05" and "+5" are numbers too.
static BOOL is_symbol_name(NSString *name) {
  static NSRegularExpression *letter, *number;
  static dispatch_once_t once;
  dispatch_once(&once, ^{
    letter = [NSRegularExpression regularExpressionWithPattern:@"\\A[A-Z]\\z" options:0 error:nil];
    number = [NSRegularExpression regularExpressionWithPattern:@"\\A[+-]?[0-9]+\\z" options:0 error:nil];
  });
  NSRange all = NSMakeRange(0, name.length);
  if ([letter numberOfMatchesInString:name options:0 range:all]) return YES;
  if (![number numberOfMatchesInString:name options:0 range:all]) return NO;
  double value = name.doubleValue;
  return value >= 0 && value <= 50;
}

NSString *bs_ui_symbol_name(BSTrayItem *item) {
  if (!is_symbol_name(item.name)) return nil;
  NSString *shape = item.is_mode ? @"circle" : item.active ? @"square.fill" : @"square";
  return [NSString stringWithFormat:@"%@.%@", item.name.lowercaseString, shape];
}

static BSPiece *item_piece(BSTrayItem *item) {
  BSPiece *p;
  if (contains_emoji(item.name)) {
    p = text_piece(item.name, large_title(NO, NO));
    p.size = NSMakeSize(p.size.width, kItemSize);
  } else {
    NSString *symbol = bs_ui_symbol_name(item);
    p = (symbol ? symbol_piece(symbol) : nil) ?: box_piece(item.name, item.active);
  }
  return item.has_fullscreen_windows ? with_fullscreen_border(p) : p;
}

static BSPiece *workspace_piece(BSTrayWorkspace *workspace, BOOL active, CGFloat alpha) {
  BSTrayItem *item = [BSTrayItem new];
  item.name = workspace.name;
  item.active = active;
  item.has_fullscreen_windows = workspace.has_fullscreen_windows;
  BSPiece *p = item_piece(item);
  p.alpha = alpha;
  return p;
}

static void add_squares(NSMutableArray<BSPiece *> *row, NSArray<BSTrayItem *> *items) {
  for (BSTrayItem *item in items) {
    [row addObject:item_piece(item)];
    if (item.is_mode) [row addObject:text_piece(@":", large_title(YES, YES))];
  }
}

static void add_hidden_workspaces(NSMutableArray<BSPiece *> *row, BSModel *model) {
  NSPredicate *hidden = [NSPredicate predicateWithFormat:@"effectively_empty == NO AND visible == NO"];
  NSArray<BSTrayWorkspace *> *workspaces = [model.workspaces filteredArrayUsingPredicate:hidden];
  if (!workspaces.count) return;
  NSFont *font = large_title(NO, YES);
  NSSize size = text_size(@"|", font);
  BSPiece *bar = piece(NSMakeSize(size.width, size.height + 6), ^(NSRect rect, NSColor *color) {
    draw_text(@"|", font, color, NSOffsetRect(rect, 0, 3));
  });
  bar.alpha = 0.6;
  [row addObject:bar];
  for (BSTrayWorkspace *w in workspaces) [row addObject:workspace_piece(w, NO, 0.6)];
}

static void add_ordered(NSMutableArray<BSPiece *> *row, BSModel *model) {
  for (BSTrayItem *item in model.items) {
    if (!item.is_mode) continue;
    add_squares(row, @[ item ]);
    break;
  }
  for (BSTrayWorkspace *w in model.workspaces) {
    if (!w.effectively_empty || w.visible) [row addObject:workspace_piece(w, w.focused, w.visible ? 1 : 0.5)];
  }
}

static NSArray<BSPiece *> *row_for(BSModel *model, BSStyle style) {
  NSMutableArray<BSPiece *> *row = [NSMutableArray new];
  if (model.config_has_warnings || model.accessibility_lost) [row addObject:symbol_piece(@"exclamationmark.triangle.fill")];
  if ([style isEqual:BSStyleSquares]) {
    add_squares(row, model.items);
  } else if ([style isEqual:BSStyleI3]) {
    add_squares(row, model.items);
    add_hidden_workspaces(row, model);
  } else if ([style isEqual:BSStyleI3Ordered]) {
    add_ordered(row, model);
  } else if (model.text.length) {
    [row addObject:text_piece(model.text, large_title([style isEqual:BSStyleMonospacedText], NO))];
  }
  return row;
}

static void draw_row(NSArray<BSPiece *> *row, CGFloat height, NSColor *color) {
  CGContextRef context = NSGraphicsContext.currentContext.CGContext;
  CGFloat x = 0;
  for (BSPiece *p in row) {
    // The layer keeps the blend modes and the opacity of a piece to itself.
    [NSGraphicsContext saveGraphicsState];
    CGContextSetAlpha(context, p.alpha);
    CGContextBeginTransparencyLayer(context, NULL);
    p.draw(NSMakeRect(x, (height - p.size.height) / 2, p.size.width, p.size.height), color);
    CGContextEndTransparencyLayer(context);
    [NSGraphicsContext restoreGraphicsState];
    x += p.size.width + kSpacing;
  }
}

NSImage *bs_ui_label(BSModel *model, BSStyle style) {
  NSArray<BSPiece *> *row = row_for(model, style);
  if (!row.count) return nil;
  CGFloat width = kSpacing * (CGFloat)(row.count - 1), height = 0;
  BOOL emoji = NO;
  for (BSPiece *p in row) {
    width += p.size.width;
    height = MAX(height, p.size.height);
    emoji |= p.emoji;
  }
  NSImage *image = [NSImage imageWithSize:NSMakeSize(width / 2, height / 2)
                                  flipped:NO
                           drawingHandler:^BOOL(__unused NSRect rect) {
    NSAppearanceName name = [NSAppearance.currentDrawingAppearance
        bestMatchFromAppearancesWithNames:@[ NSAppearanceNameAqua, NSAppearanceNameDarkAqua ]];
    // A template image only needs the shape. macOS picks its colour.
    BOOL white = emoji && [name isEqual:NSAppearanceNameDarkAqua];
    CGContextScaleCTM(NSGraphicsContext.currentContext.CGContext, 0.5, 0.5);
    draw_row(row, height, white ? NSColor.whiteColor : NSColor.blackColor);
    return YES;
  }];
  // A template would turn an emoji into a blob of one colour.
  image.template = !emoji;
  image.accessibilityDescription = model.text;
  return image;
}
