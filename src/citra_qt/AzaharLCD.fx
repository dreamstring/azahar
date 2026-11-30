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
    const float2 stepUV = (rect.zw - rect.xy) / nativeSize;
    const float3 center = ReadLCD(pos, rect);
    const float3 nearby = (ReadLCD(pos + float2(stepUV.x, 0), rect) +
                           ReadLCD(pos - float2(stepUV.x, 0), rect) +
                           ReadLCD(pos + float2(0, stepUV.y), rect) +
                           ReadLCD(pos - float2(0, stepUV.y), rect)) * 0.25;
    const float3 clean = saturate(center + (center - nearby) * 0.10);
    const float line = cos(6.283185 * uv.y * nativeSize.y);
    const float lineAmount = 0.075 * smoothstep(1.0, 2.0, size.y / nativeSize.y);
    return clean * (1.0 - lineAmount * (0.5 + 0.5 * line));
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
