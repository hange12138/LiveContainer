//
//  ResizeHandleView.m
//  LiveContainer
//
//  Created by Duy Tran on 2/6/25.
//
//  Redrawn 2026-12-12 as zContainer's small-window
//  resize handle: a white arc in the bottom-right
//  corner, following the window's corner curve,
//  instead of the old translucent triangle wedge.
//  The view itself stays 44x44 so the grab area is
//  unchanged; only the drawing changed. (The corner
//  wedges that reused this view are retired — the
//  floating traffic-light capsule replaced them.)
//
#import "ResizeHandleView.h"

@implementation ResizeHandleView
- (void)setStrokeColor:(UIColor *)strokeColor {
    if (_strokeColor == strokeColor) return;
    _strokeColor = strokeColor;
    [self setNeedsDisplay];
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    self.backgroundColor = UIColor.clearColor;
    self.opaque = NO;
    self.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleTopMargin;
    return self;
}

- (void)drawRect:(CGRect)rect {
    // An arc concentric with the window's 28pt corner,
    // inset a few points from the corner, spanning
    // the bottom-right quadrant's middle — the arc
    // zContainer draws on its small window.
    CGFloat inset = 7;
    CGFloat radius = 28 - inset;
    CGPoint center = CGPointMake(rect.size.width - 28, rect.size.height - 28);
    UIBezierPath *arc = [UIBezierPath bezierPathWithArcCenter:center
                                                       radius:radius
                                                   startAngle:M_PI_4 * 0.35
                                                     endAngle:M_PI_4 * 1.65
                                                    clockwise:YES];
    arc.lineCapStyle = kCGLineCapRound;
    if (self.strokeColor) {
        arc.lineWidth = 3.5;
        [self.strokeColor setStroke];
        [arc stroke];
        return;
    }
    // No sampled colour to trust: the white arc over a
    // slightly wider dark one, so a thin dark edge outlines
    // it on a light guest and the white itself carries on a
    // dark one.
    arc.lineWidth = 5.5;
    [[UIColor.blackColor colorWithAlphaComponent:0.35] setStroke];
    [arc stroke];
    arc.lineWidth = 3.5;
    [[UIColor.whiteColor colorWithAlphaComponent:0.85] setStroke];
    [arc stroke];
}
@end
