#include "ReShade.fxh"

uniform int SourceLayout < ui_type="combo"; ui_items="Large\0Side by side\0Stack\0"; > = 0;

// Citra Large Screen, upright off, primary on the left, size ratio 3.
static const float frameRatio = 16.0 / 9.0;
static const float nativeRatio = (400.0 + 320.0 / 3.0) / 240.0;

float4 NormalizeFrame(float4 pos : SV_Position, float2 uv : TEXCOORD) : SV_Target
{
    if (SourceLayout != 0) {
        // Reconstruct the same normalized top LCD that Large Screen feeds into Before.
        float2 size=float2(BUFFER_WIDTH,BUFFER_HEIGHT);
        float2 logical=(uv-0.5)*float2(400.0+320.0/3.0,(400.0+320.0/3.0)*9.0/16.0)
                      +float2((400.0+320.0/3.0)*0.5,120);
        if(any(logical<0)||any(logical>=float2(400,240))) return float4(0,0,0,1);
        float2 lo, hi;
        if(SourceLayout==2){
            float k=min(size.x/1760.0,size.y/1160.0);
            lo=floor(size*0.5+float2(-400,-456)*k+0.5);
            hi=floor(size*0.5+float2(400,24)*k+0.5);
        } else {
            float width=min(size.x,size.y*3.0);
            float2 total=floor(float2(width,width/3.0)+0.5);
            lo=floor((size-total)*0.5);
            hi=lo+floor(float2(total.y*400.0/240.0,total.y)+0.5);
        }
        return tex2D(ReShade::BackBuffer,clamp(lerp(lo,hi,logical/float2(400,240)),lo+0.5,hi-0.5)/size);
    }
    float aspect = float(BUFFER_WIDTH) / float(BUFFER_HEIGHT);
    float nativeWidth = min(1.0, nativeRatio / aspect);
    float2 source = 0.5 + (uv - 0.5) * nativeWidth * float2(1.0, aspect / frameRatio);
    if (any(source < 0.0) || any(source > 1.0))
        return float4(0,0,0,1);
    return tex2D(ReShade::BackBuffer, source);
}
uniform bool ExtendBlackFrame = false;
texture FrameExtensions < source="LargeBlackExtensions.png"; > { Width=2560; Height=256; Format=RGBA8; };
sampler ExtensionSampler { Texture=FrameExtensions; };
float4 PresentFrame(float4 pos : SV_Position, float2 uv : TEXCOORD) : SV_Target
{
    float aspect = float(BUFFER_WIDTH) / float(BUFFER_HEIGHT);
    float2 scale = min(float2(1,1), float2(frameRatio / aspect, aspect / frameRatio));
    float2 frame = (uv - 0.5) / scale + 0.5;
    if (ExtendBlackFrame && (frame.y<0 || frame.y>1) && frame.x>=0 && frame.x<=1) {
        float distancePx=max(-frame.y,frame.y-1)*1440;
        float row=min(distancePx,127.0);
        if(distancePx>127) row=127-abs(frac((distancePx-127)/96.0)*2-1)*48;
        return tex2D(ExtensionSampler,float2(frame.x,((frame.y<0?0:128)+row+0.5)/256.0));
    }
    if (any(frame < 0.0) || any(frame > 1.0))
        return float4(0,0,0,1);
    return tex2D(ReShade::BackBuffer, frame);
}
technique Normalize { pass { VertexShader = PostProcessVS; PixelShader = NormalizeFrame; } }
technique Present { pass { VertexShader = PostProcessVS; PixelShader = PresentFrame; } }
