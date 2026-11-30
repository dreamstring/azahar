#include "ReShade.fxh"

uniform float4 TopLCD = 0;
uniform float4 BottomLCD = 0;

float3 ReadLCD(float2 uv, float4 rect)
{
    const float2 pixel = float2(BUFFER_RCP_WIDTH, BUFFER_RCP_HEIGHT);
    return tex2D(ReShade::BackBuffer, clamp(uv, rect.xy + pixel * 0.5,
                                           rect.zw - pixel * 0.5)).rgb;
}

float3 DrawLCD(float2 pos, float4 rect, float2 nativeSize, float3 original)
{
    if (any(pos < rect.xy) || any(pos >= rect.zw))
        return original;

    const float2 size = (rect.zw - rect.xy) * float2(BUFFER_WIDTH, BUFFER_HEIGHT);
    const float2 uv = (pos - rect.xy) / (rect.zw - rect.xy);
    const float2 margin = float2(0.035, 0.044);
    const float2 inset = (uv - margin) / (1.0 - 2.0 * margin);
    const float2 reflected = 1.0 - abs(1.0 - abs(inset));
    const float2 sampleUV = lerp(rect.xy, rect.zw, reflected);

    const float2 stepUV = (rect.zw - rect.xy) / nativeSize;
    const float3 center = ReadLCD(sampleUV, rect);
    const float3 nearby = (ReadLCD(sampleUV + float2(stepUV.x, 0), rect) +
                           ReadLCD(sampleUV - float2(stepUV.x, 0), rect) +
                           ReadLCD(sampleUV + float2(0, stepUV.y), rect) +
                           ReadLCD(sampleUV - float2(0, stepUV.y), rect)) * 0.25;
    const float3 clean = saturate(center + (center - nearby) * 0.10);
    const float line = cos(6.283185 * reflected.y * nativeSize.y);
    const float lineAmount = 0.075 * smoothstep(1.0, 2.0, size.y / nativeSize.y);
    const float3 panel = clean * (1.0 - lineAmount * (0.5 + 0.5 * line));

    const float2 over = max(-inset, inset - 1.0);
    const float edge = max(over.x, over.y);
    const float seam = 1.0 / max(1.0, min(size.x, size.y));
    const float3 reflection = lerp(center, nearby, 0.65) * (0.44 - saturate(edge * 12.0) * 0.20);
    const float3 glass = lerp(panel, reflection, smoothstep(-seam, seam, edge));

    const float radius = min(size.x, size.y) * 0.032;
    const float2 q = abs((uv - 0.5) * size) - size * 0.5 + radius;
    const float distance = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - radius;
    const float rim = 1.0 - smoothstep(0.0, 1.5, -distance);
    return lerp(lerp(glass, float3(0.035, 0.035, 0.038), rim * 0.72),
                float3(0.0, 0.0, 0.0), smoothstep(-0.5, 0.5, distance));
}

float4 RenderLCD(float4 pos : SV_Position, float2 uv : TEXCOORD) : SV_Target
{
    float3 color = tex2D(ReShade::BackBuffer, uv).rgb;
    color = DrawLCD(uv, TopLCD, float2(400, 240), color);
    color = DrawLCD(uv, BottomLCD, float2(320, 240), color);
    return float4(color, 1.0);
}

technique AzaharLCD
{
    pass { VertexShader = PostProcessVS; PixelShader = RenderLCD; }
}
