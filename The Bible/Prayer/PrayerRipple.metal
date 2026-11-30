#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

/// A stone dropped in a pond. Rings travel out from `origin` at `speed` points a second; as one
/// passes, each pixel is pushed toward or away from the origin, so the picture itself ripples
/// rather than having rings drawn over it. Each point's wave dies away at `decay`, and the whole
/// effect is scaled by `amplitude`, which the caller brings to zero so the water goes still.
[[ stitchable ]]
half4 prayerRipple(float2 position, SwiftUI::Layer layer, float2 origin, float time,
                   float amplitude, float frequency, float decay, float speed) {
    float2 offset = position - origin;
    float distance = length(offset);

    // A ring only reaches a point after travelling to it; before that the point is still.
    float localTime = max(0.0, time - distance / speed);
    float ripple = amplitude * sin(frequency * localTime) * exp(-decay * localTime);

    float2 direction = distance > 0.001 ? offset / distance : float2(0.0);
    half4 color = layer.sample(position + ripple * direction);

    // Crests catch a little light and troughs a little shade, like the surface of water.
    color.rgb += half(0.1 * ripple / max(amplitude, 0.001) * min(amplitude, 1.0)) * color.a;
    return color;
}
