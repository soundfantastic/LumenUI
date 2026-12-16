#ifndef LumenShaderTypes_h
#define LumenShaderTypes_h

#include <simd/simd.h>

// Shared between Swift and Metal. Keep float4 members first so the
// layout is identical on both sides without manual padding.
typedef struct {
    simd_float4 accentColor;
    simd_float4 trackColor;
    simd_float4 bodyColor;
    simd_float4 labelColor;  // text and idle icons
    simd_float2 size;      // view size in points
    float scale;           // pixels per point
    float time;            // seconds
    float value;           // normalized 0...1
    float pressed;         // animated 0...1
    float hover;           // animated 0...1
    float enabled;         // 0 or 1
    float radius;          // control radius in points
    float ticks;           // number of tick marks, 0 = none
} LUControlUniforms;

// Labels rendered into a mask texture (texture 0). Rects (buffer 2) are
// float4(x, y, width, height) in points, top-left origin.
typedef struct {
    simd_float4 idleColor;
    simd_float4 activeColor;
    int count;
    int active;            // -1 = none
} LULabelInfo;

// XY pad state (buffer 1). Trail points (buffer 2) are
// float4(x, y, life, 0) with x, y normalized 0...1 (y up), life 1 -> 0.
typedef struct {
    simd_float2 position;  // normalized 0...1, y up
    int trailCount;
    int gridDivisions;     // 0 = no grid
} LUXYPadInfo;

// Envelope editor state (buffer 1). All positions in points, centered, y up.
// The curve itself is a polyline of float2 points (buffer 2).
typedef struct {
    simd_float4 area;          // left, bottom, right, top of the plot
    simd_float2 nodes[5];      // start, peak, decay end, release start, end
    simd_float2 playhead;      // point on the curve
    int pointCount;
    int activeNode;            // index into nodes, -1 = none
    float showPlayhead;        // 0 or 1
    float padding;
} LUEnvelopeInfo;

// Spectrum scope state (buffer 1). Values (buffer 2) and peaks (buffer 3)
// are float arrays of `count` entries: 0...1 levels, or -1...1 samples in
// waveform mode. Positions in points, centered, y up.
typedef struct {
    simd_float4 area;          // left, bottom, right, top of the plot
    float gridX[8];            // normalized x of vertical grid lines
    int count;
    int mode;                  // 0 bars, 1 line, 2 waveform
    int gridXCount;
    float barGap;              // fraction of a band left empty between bars
    float showPeaks;           // 0 or 1
    float padding[3];
} LUScopeInfo;

// Level meter state (buffer 1). Levels are normalized 0...1 along the meter.
typedef struct {
    simd_float4 area;          // left, bottom, right, top (points, centered, y up)
    simd_float4 warnColor;
    simd_float4 clipColor;
    float levels[8];           // main bar per channel
    float peaks[8];            // peak hold per channel
    float clips[8];            // clip light per channel, 0...1
    int channels;
    int segments;              // 0 = smooth bar
    int vertical;              // 1 = vertical, 0 = horizontal
    float warnStart;           // normalized start of the warning zone
    float clipStart;           // normalized start of the clip zone
    float clipLight;           // length of the clip light in points (0 = none)
    float padding[2];
} LUMeterInfo;

// Progress ring state (buffer 1). The percentage is drawn from a digit
// atlas (texture 0): cells 0-9 are digits, cell 10 is '%'.
typedef struct {
    float lineWidth;           // ring thickness in points
    float indeterminate;       // 0 or 1
    float headAngle;           // comet head, radians clockwise from top
    float tailLength;          // comet tail, radians
    int glyphs[4];             // atlas cells to draw, left to right
    int glyphCount;            // 0 = no text
    float cellWidth;           // points
    float cellHeight;          // points
    float atlasCells;          // cells in the atlas
} LUProgressInfo;

// Button state (buffer 1), shared by all button variants. The title is a
// coverage mask (texture 0) covering `textRect`, centered at the origin.
typedef struct {
    simd_float4 textRect;      // x, y (bottom-left, points, y up), width, height
    simd_float4 fillColor;     // face / fill / LED / icon color
    simd_float4 textColor;     // text on dark surfaces
    simd_float4 inkColor;      // text on fillColor
    simd_float4 ripples[4];    // x, y (points), age in seconds (< 0 = unused), 0
    float progress;            // hold fill 0...1, icon pop 0...1
    float phase;               // ripple: 0 idle, 1 loading, 2 done; hold: 2 confirmed
    float phaseTime;           // seconds since the phase began
    float squashX;             // jelly scale
    float squashY;
    float burstTime;           // seconds since the burst, < 0 = none
    float onAmount;            // animated latch / toggle state 0...1
    float cornerRadius;        // points
    float hasText;             // 0 or 1
    float time;                // seconds, for continuous motion
    float icon;                // 0 heart, 1 star
    float padding;
} LUButtonInfo;

// Segmented control state (buffer 1). Titles are one mask (texture 0)
// covering `textRect`. Positions in points, centered, y up.
typedef struct {
    simd_float4 textRect;      // x, y (bottom-left), width, height of the title mask
    simd_float4 pill;          // left x, right x, half height, 0
    simd_float4 inkColor;      // titles over the pill
    simd_float4 textColor;     // titles over the track
    int segmentCount;
    int hoverIndex;            // -1 = none
    float segmentWidth;
    float inset;               // gap between track and pill
    float hasText;
    float padding[3];
} LUSegmentedInfo;

// Range slider state (buffer 1). Value labels are one mask (texture 0)
// covering `textRect`. Positions in points, centered, y up.
typedef struct {
    simd_float4 textRect;      // x, y (bottom-left), width, height of the label mask
    float lower;               // normalized 0...1
    float upper;               // normalized 0...1
    float trackY;              // track center
    float thumbRadius;
    float lowerPressed;        // animated 0...1
    float upperPressed;
    float rangePressed;        // dragging the whole range
    float hasText;
    float labelSplitX;         // labels left of this x belong to the lower thumb
    float padding[3];
} LURangeSliderInfo;

// Color wheel state (buffer 1). Hue 0...1 starts at the right and runs
// counterclockwise; saturation is the distance from the center. Brightness
// lives on an arc around the disc. Sizes in points.
typedef struct {
    simd_float4 selectedColor; // sRGB of the current color
    float hue;
    float saturation;
    float brightness;
    float discRadius;
    float ringInner;
    float ringOuter;
    float discPressed;         // animated 0...1
    float ringPressed;         // animated 0...1
    float loupe;               // animated 0...1
    float padding[3];
} LUColorWheelInfo;

// Liquid gauge state (buffer 1). The percentage is a mask (texture 0)
// covering `textRect`. Sizes in points.
typedef struct {
    simd_float4 textRect;      // x, y (bottom-left, centered, y up), width, height
    simd_float4 inkColor;      // text over the liquid
    float level;               // displayed level 0...1
    float amplitude;           // wave height in points
    float phase;               // wave phase, advances over time
    float tilt;                // surface slope (dy / dx)
    float shape;               // 0 capsule, 1 circle
    float hasText;
    float cornerRadius;
    float padding;
} LUGaugeInfo;

// Radial menu state (buffer 1). Icons are cells of an atlas (texture 0).
// Positions in points, centered, y up.
typedef struct {
    simd_float4 petals[8];     // x, y, radius, highlight 0...1
    int count;
    float open;                // 0...1
    float centerRadius;
    float centerPressed;       // animated 0...1
    float goo;                 // smooth-union radius for the liquid joins
    float atlasCells;          // icon cells in the atlas
    float flash;               // selection flash 0...1
    float hasIcons;
} LURadialMenuInfo;

// Gooey tab bar state (buffer 1). Icons: atlas (texture 0). Titles: mask
// (texture 1) covering `textRect`. Positions in points, centered, y up.
typedef struct {
    simd_float4 bar;           // center x, center y, half width, half height
    simd_float4 head;          // x, y, radius, 0: leading blob
    simd_float4 tail;          // x, y, radius, 0: trailing blob
    simd_float4 textRect;      // title mask rect
    int count;
    int selected;
    float tabWidth;
    float goo;                 // smooth-union radius
    float atlasCells;
    float hasIcons;
    float hasText;
    float iconSize;            // points
    float iconY;               // icon center y in the bar
    float headIcon;            // 0...1: the selected icon riding in the bubble
    float hoverIndex;          // -1 = none
    float padding;
} LUTabBarInfo;

// Text field chrome. Rects are (x, y, width, height) in points, centered
// on the view, y up. The text itself is a system text field on top.
typedef struct {
    simd_float4 field;        // field surface
    simd_float4 labelRest;    // label rect when it sits where the text goes
    simd_float4 labelFloat;   // label rect when floated above the text
    simd_float4 errorColor;
    simd_float2 caret;        // caret center
    float focus;              // animated 0...1
    float floatAmount;        // label: 0 resting, 1 floated
    float labelVisible;       // 0...1
    float caretVisible;       // 0...1
    float caretHeight;        // points
    float invalid;            // animated 0...1
    float shake;              // horizontal offset, points
    float cornerRadius;
    float hasLabel;
    float padding;
} LUTextFieldInfo;

// Stepper. Value text rects are (x, y, width, height) in points, centered
// on the view, y up, already offset for the roll.
typedef struct {
    simd_float4 currentRect;
    simd_float4 previousRect;
    float roll;               // 0...1 eased progress of the value change
    float direction;          // +1 rolled up (increment), -1 down
    float minusPressed;       // animated 0...1
    float plusPressed;
    float minusHover;
    float plusHover;
    float minusEnabled;       // animated 0...1 (0 at the limit)
    float plusEnabled;
    float buttonWidth;        // points
    float bump;               // horizontal nudge of the value, points
    float hasCurrent;
    float hasPrevious;
} LUStepperInfo;

// Popup button (menu trigger).
typedef struct {
    simd_float4 textRect;     // title mask rect, centered points, y up
    float open;               // animated 0...1, turns the chevron
    float hasText;
    float chevronX;           // chevron center x
    float split;              // 1: split button (main action + menu segment)
    float dividerX;           // split: x of the seam between the segments
    float pressedSegment;     // split: -1 none, 0 main, 1 menu
    float hoverSegment;       // split: -1 none, 0 main, 1 menu
    float pressAmount;        // split: animated press of pressedSegment
} LUPopupButtonInfo;

// Popup menus. Every look draws up to LU_MENU_MAX item slots; the Swift side
// lays them out (position, rotation, scale, fade) and the shader draws them.
// Rects are (center x, center y, width, height) in points, centered on the
// view, y up.
#define LU_MENU_MAX 16

typedef struct {
    simd_float4 panel;
    simd_float4 anchor;                   // the popup button
    simd_float4 highlight;
    simd_float4 textColor;
    simd_float4 inkColor;                 // text on the accent highlight
    simd_float4 destructiveColor;
    simd_float4 items[LU_MENU_MAX];
    simd_float4 itemParams[LU_MENU_MAX];  // rotation, vertical scale, alpha, emphasis
    int itemFlags[LU_MENU_MAX];           // 1 destructive, 2 disabled, 4 icon; atlas cell << 8
    simd_float2 light;                    // spotlight center
    simd_float2 cell;                     // text atlas cell size, points
    int count;
    int highlightSlot;                    // -1 none
    int checkedSlot;                      // -1 none
    float open;                           // 0...1
    float checkProgress;                  // 0...1, the checkmark draws itself
    float textCells;
    float iconCells;
    float iconSize;
    float hasIcons;
    float cornerRadius;
    float goo;                            // liquid: smooth-union radius
    float chosen;                         // 0...1 flash of the chosen item
} LUMenuInfo;

// Tooltip bubble. Centered points, y up.
typedef struct {
    simd_float4 bubble;       // center x, center y, width, height
    simd_float4 textRect;     // lower-left x, y, width, height of the text mask
    simd_float2 tip;          // arrow tip
    float appear;             // 0...1
    float direction;          // +1 bubble above the anchor (arrow points down), -1 below
    float cornerRadius;
    float arrowWidth;
    float arrowHeight;
    float hasText;
} LUTooltipInfo;

// Toast. Centered points, y up.
typedef struct {
    simd_float4 pill;         // center x, center y, width, height (at rest scale)
    simd_float4 textRect;     // lower-left x, y, width, height of the text mask
    simd_float4 kindColor;
    simd_float2 squash;       // horizontal and vertical scale around the center
    simd_float2 iconCenter;
    float iconSize;
    float progress;           // remaining time, 1...0 (negative: no countdown)
    float appear;             // 0...1
    float hasIcon;
    float hasText;
    float cornerRadius;
    float pressed;
    float padding;
} LUToastInfo;

// List row. Centered points, y up.
#define LU_ROW_MAX_ACTIONS 3
#define LU_ROW_TEXTS 4

typedef struct {
    simd_float4 iconTile;                        // center x, center y, size (0: none), corner radius
    simd_float4 iconColor;
    simd_float4 actionColors[LU_ROW_MAX_ACTIONS];
    simd_float4 texts[LU_ROW_TEXTS];             // left x, center y, atlas cell (-1: none), alpha
    simd_float4 textScale;                       // size of each text relative to the atlas
    simd_float2 ripple;                          // where the press started
    simd_float2 cell;                            // text atlas cell size, points
    float rippleAge;                             // seconds since the press (-1: none)
    float swipe;                                 // content offset, points (negative: actions shown)
    float actionCount;
    float actionWidth;                           // width of one action when fully revealed
    float fullSwipe;                             // 0...1, first action taking over the row
    float accessory;                             // 0 none, 1 chevron, 2 checkmark, 3 value, 4 badge, 5 switch
    float accessoryX;                            // accessory center x
    float toggleOn;                              // animated 0...1
    float selected;                              // animated 0...1
    float position;                              // 0 plain, 1 single, 2 first, 3 middle, 4 last
    float separatorInset;                        // separator start x (left edge = 0)
    float textCells;
    float iconCells;
    float badgeWidth;
    float unit;                                  // row height / standard height: scales the details
    float padding;
} LUListRowInfo;

// Piano keyboard. Keys are numbered from lowestNote (a white key).
#define LU_PIANO_MAX_KEYS 88

typedef struct {
    simd_float4 keys[LU_PIANO_MAX_KEYS];  // glow, velocity, down (0...1), mark (0 none, 1 scale tone, 2 root)
    int lowestNote;
    int keyCount;
    int whiteCount;
    float blackHeight;                    // fraction of the key height
    float topInset;                       // points above the keys for the glow
    float padding[3];
} LUPianoInfo;

// Parametric EQ. Coefficients are normalized biquads (a0 = 1).
#define LU_EQ_MAX_BANDS 8
#define LU_EQ_SPECTRUM 64

typedef struct {
    simd_float4 coeffs[LU_EQ_MAX_BANDS];   // b0, b1, b2, a1
    simd_float4 coeffs2[LU_EQ_MAX_BANDS];  // a2, enabled, node x, node y (centered points, y up)
    float spectrum[LU_EQ_SPECTRUM];        // 0...1, log-spaced from minFreq to maxFreq
    simd_float4 plot;                      // lower-left x, y, width, height (centered points, y up)
    simd_float4 labelRect;                 // axis labels mask
    int bandCount;
    int selected;                          // -1 none
    float minFreq;
    float maxFreq;
    float rangeDB;                         // plot spans -rangeDB...+rangeDB
    float sampleRate;
    float hasSpectrum;
    float hasLabels;
} LUEQInfo;

// Step sequencer. Cell i = row * steps + step.
#define LU_SEQ_MAX_CELLS 256

typedef struct {
    simd_float4 cells[LU_SEQ_MAX_CELLS / 4];       // animated on amount, four cells per vector
    simd_float4 velocities[LU_SEQ_MAX_CELLS / 4];
    simd_float4 grid;                              // lower-left x, y, width, height of the steps
    simd_float4 labelRect;
    float playhead;                                // fractional step; negative: stopped
    int rows;
    int steps;
    float stepsPerBeat;
    float hasLabels;
    float padding[3];
} LUSequencerInfo;

// Fretboard. String 0 is the lowest, drawn at the bottom.
#define LU_FRET_MAX_STRINGS 8
#define LU_FRET_MAX_MARKS 64

typedef struct {
    simd_float4 strings[LU_FRET_MAX_STRINGS];  // amplitude, phase, fretted at (fret, 0 = open), glow
    simd_float4 marks[LU_FRET_MAX_MARKS];      // string, fret, kind (1 scale tone, 2 root), alpha
    simd_float4 board;                         // lower-left x, y, width, height (centered points, y up)
    int stringCount;
    int fretCount;
    int markCount;
    float nutWidth;
} LUFretboardInfo;

// Strobe tuner. Rects: lower-left x, y, width, height (centered points, y up).
typedef struct {
    simd_float4 strobe;
    simd_float4 noteRect;
    simd_float4 centsRect;
    simd_float4 tuneColor;     // color when in tune
    float offset;              // strobe travel, points
    float cents;               // smoothed, -50...50
    float inTune;              // 0...1
    float signal;              // 0...1, fades out without pitch
    float hasNote;
    float hasCents;
    float padding[2];
} LUTunerInfo;

// Pad grid. Pad i = row * columns + column, row 0 at the top.
#define LU_PAD_MAX 64
#define LU_PAD_RIPPLES 8

typedef struct {
    simd_float4 pads[LU_PAD_MAX];          // glow, pressure, state (0 empty, 1 loaded, 2 playing), down
    simd_float4 ripples[LU_PAD_RIPPLES];   // column, row, age in seconds (negative: none), strength
    simd_float4 grid;                      // lower-left x, y, width, height
    simd_float2 cell;                      // title atlas cell, points
    int columns;
    int rows;
    float gap;
    float textCells;
    float hasTitles;
    float titleScale;
} LUPadGridInfo;

// Waveform editor. Columns (min, max, rms, unused) come in buffer(2).
typedef struct {
    simd_float4 area;                      // lower-left x, y, width, height
    simd_float4 selection;                 // start x, end x, has selection, looping
    simd_float4 labelRect;
    float playheadX;                       // below -1e4: none
    int columns;
    float columnWidth;                     // points per column
    float hasLabels;
    float amplitudeScale;
    float padding[3];
} LUWaveformInfo;

// Vectorscope. The phosphor image is texture(0), labels texture(1).
typedef struct {
    simd_float4 scope;                     // center x, center y, radius, unused
    simd_float4 labelRect;
    float correlation;                     // -1...1
    float hasLabels;
    float meterY;
    float meterWidth;
} LUVectorscopeInfo;

// Text. Glyph outlines become signed distance fields in a shared atlas
// (compute), and text masks are drawn from it (render). Atlas units are
// "reference pixels": 64 per em.
#define LU_GLYPH_EM 64.0
#define LU_GLYPH_SPREAD 8.0

typedef struct {
    simd_uint2 origin;          // atlas texel of the cell's top-left
    simd_uint2 size;            // cell size in texels
    unsigned int firstSegment;  // into the segment buffer (float4: x0, y0, x1, y1, cell texels, y down)
    unsigned int segmentCount;
} LUGlyphJob;

typedef struct {
    simd_float4 rect;           // target pixels: x, y (top-down), width, height
    simd_float4 uv;             // atlas: u0, v0, u1, v1
    float pixelsPerUnit;        // target pixels per reference pixel
    float padding[3];
} LUGlyphQuad;

// Vectorscope phosphor (compute). Samples are float2 (left, right).
typedef struct {
    float gain;
    float weight;              // brightness per sample
    float decay;               // per frame
    unsigned int count;        // samples this frame
    unsigned int resolution;   // phosphor grid is resolution x resolution
    float padding[3];
} LUPhosphorInfo;

// Waveform column summaries (compute): column c covers samples
// start + startFraction + c * span ..< + span.
typedef struct {
    unsigned int start;
    float startFraction;
    float span;
    unsigned int columns;
    unsigned int sampleCount;
    float padding[3];
} LUWaveformColumnsInfo;

// Slide to confirm. Positions in points, centered, y up.
typedef struct {
    simd_float4 textRect;      // title mask (texture 0)
    simd_float4 doneRect;      // confirmed title mask (texture 1)
    simd_float4 track;         // x, y (bottom-left), width, height
    simd_float4 doneColor;
    float thumbX;              // thumb left edge
    float stretch;             // extra thumb length while it moves fast
    float stretchSide;         // +1 the thumb trails to the left, -1 to the right
    float done;                // animated 0...1 once confirmed
    float progress;            // 0...1 along the track
    float hasText;
    float hasDone;
    float padding;
} LUSlideInfo;

// Morphing action button. Positions in points, centered, y up.
#define LU_ACTION_MAX 6

typedef struct {
    simd_float4 items[LU_ACTION_MAX];  // x, y, scale 0...1, highlight 0...1
    simd_float4 labelRect;             // hub label mask (texture 1)
    simd_float2 hub;                   // main button centre
    float hubRadius;
    float itemRadius;
    float open;                        // 0...1
    float labelWidth;                  // how far the hub stretches into a pill, points
    float labelSide;                   // +1 the pill grows right, -1 left
    float hasLabel;
    float iconSize;
    float iconCells;
    int count;
    int pressedIndex;                  // -1 none, 0..<count items, count = the hub
    float hubPress;
    float padding[3];
} LUActionButtonInfo;

// Transport buttons. Positions in points, centered, y up.
#define LU_TRANSPORT_MAX 6

typedef struct {
    simd_float4 buttons[LU_TRANSPORT_MAX];  // x, y, radius, kind (0 play, 1 stop, 2 record, 3 rewind, 4 forward)
    simd_float4 state[LU_TRANSPORT_MAX];    // pressed, hover, active (playing / recording), play-to-pause morph
    simd_float4 group;                      // joined: x, y (bottom-left), width, height; width 0 = separate
    float time;
    int count;
    float padding[2];
} LUTransportInfo;

// Slider variants (liquid, string, ruler, stepped, scrubber, gradient, arc,
// bipolar, bars). Positions in points, centered, y up. Arc: track = centre x,
// centre y, radius, stroke width.
#define LU_VSLIDER_SAMPLES 128
#define LU_VSLIDER_COLORS 8

typedef struct {
    simd_float4 track;                          // x, y (bottom-left), width, height
    simd_float4 labelRect;                      // small labels, a canvas mask (texture 0)
    simd_float4 valueRect;                      // large value text, a canvas mask (texture 1)
    simd_float4 colors[LU_VSLIDER_COLORS];      // gradient: rgb + position 0...1
    float samples[LU_VSLIDER_SAMPLES];          // scrubber: waveform levels; bars: pop per bar
    float value;                                // normalized 0...1
    float thumb;                                // normalized thumb position (springs for stepped)
    float pull;                                 // string: sideways pull in points
    float wobble;                               // liquid: slosh amplitude
    float drag;                                 // 0...1 while dragging (lens, loupe)
    float bump;                                 // detent / centre flash 0...1
    float offset;                               // ruler: position in ticks
    float tickSpacing;                          // ruler: points between ticks
    float majorEvery;                           // ruler: ticks per long tick
    float time;
    int count;                                  // stops, samples, colors or bars
    int selected;                               // stepped: chosen stop
    float hasLabels;
    float hasValue;
    float padding[2];
} LUVariantSliderInfo;

// Curve editors (easing, spline, tone curve, automation, waveshaper,
// velocity, spring, pen). One shader draws them all from primitives the
// view computes: polylines (buffer 2, float2 points), marks and stems.
// Positions in points, centered, y up.
#define LU_CURVE_MAX 4
#define LU_CURVE_POINTS 480
#define LU_CURVE_MARKS 24
#define LU_CURVE_STEMS 12

typedef struct {
    simd_float4 frame;                         // plot area: x, y (bottom-left), width, height
    simd_float4 labelRect;                     // labels, a canvas mask (texture 0)
    simd_float4 curves[LU_CURVE_MAX];          // first point, point count, style, line width
    simd_float4 curveColors[LU_CURVE_MAX];     // rgb, opacity
    simd_float4 marks[LU_CURVE_MARKS];         // x, y, kind, size
    simd_float4 markColors[LU_CURVE_MARKS];    // rgb, highlight 0...1
    simd_float4 stems[LU_CURVE_STEMS];         // segment from xy to zw
    float gridX;                               // grid divisions, 0 = none
    float gridY;
    float diagonal;                            // 1 = dashed reference diagonal
    float dashPhase;                           // points, for marching dashes
    int curveCount;
    int markCount;
    int stemCount;
    float hasLabels;
} LUCurveEditorInfo;

// Curve styles
#define LU_CURVE_LINE 0          // glowing line
#define LU_CURVE_FILLED 1        // glowing line with a fill below (x must increase)
#define LU_CURVE_CLOSED 2        // closed path, filled
#define LU_CURVE_HISTOGRAM 3     // faint fill below, no line (x must increase)
#define LU_CURVE_DASHED 4        // marching dashes
#define LU_CURVE_THIN 5          // plain thin line

// Mark kinds
#define LU_MARK_DOT 0            // point: light fill with a colored ring
#define LU_MARK_HANDLE 1         // small control handle
#define LU_MARK_SQUARE 2         // square anchor
#define LU_MARK_GLOW 3           // glowing dot
#define LU_MARK_BOX 4            // large rounded square
#define LU_MARK_TAB 5            // tab underline, size = width

#endif
