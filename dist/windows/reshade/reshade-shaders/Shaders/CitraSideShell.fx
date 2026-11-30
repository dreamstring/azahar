#include "ReShade.fxh"
#include "LargePanel.fxh"
#include "LargeTouchShadow.fxh"

texture CitraSideShellTexture < source = "SideShellAligned.png"; > {
    Width = 1983; Height = 793; Format = RGBA8;
};
sampler CitraSideShellSampler { Texture = CitraSideShellTexture; };

texture CitraMark < source="Citra3DSMark.png"; > { Width=712; Height=92; Format=RGBA8; };
sampler MarkSampler { Texture=CitraMark; };
texture SideCorners < source="SideGlassCorners.png"; > { Width=128; Height=128; Format=RGBA8; };
sampler SideCornerSampler { Texture=SideCorners; };
texture SideNativeFrame { Width = BUFFER_WIDTH; Height = BUFFER_HEIGHT; Format = RGBA8; };
sampler SideNative { Texture = SideNativeFrame; };
uniform float TouchLCD < ui_type="slider"; ui_label="Touchscreen LCD grid"; ui_min=0.0; ui_max=0.20; > = 0.045;
uniform float Reflection < ui_type="slider"; ui_min=0.0; ui_max=1.0; > = 0.58;

float2 NativeUV(float2 game) {
    float2 size = float2(BUFFER_WIDTH, BUFFER_HEIGHT);
    return (game-float2(360,120))*min(size.x/720.0,size.y/240.0)/size + 0.5;
}

float4 SaveNative(float4 pos:SV_Position,float2 uv:TEXCOORD):SV_Target {
    return tex2D(ReShade::BackBuffer,uv);
}

float3 PanelColor(bool upper,float2 local) {
    local = saturate(local);
    if(upper) return LargePanel(local);
    return tex2D(SideNative,NativeUV(float2(400,0)+clamp(local*float2(320,240),0.5,float2(319.5,239.5)))).rgb;
}

technique SideInput {
    pass { VertexShader=PostProcessVS; PixelShader=SaveNative; RenderTarget=SideNativeFrame; }

}
float ShellDistance(float2 p,float2 lo,float2 hi,float radius) {
    float2 q=abs(p-(lo+hi)*0.5)-(hi-lo)*0.5+radius;
    return length(max(q,0.0))+min(max(q.x,q.y),0.0)-radius;
}

texture CitraLacquerSample < source = "CitraLacquerDesk.png"; > { Width=380; Height=174; Format=RGBA8; };
sampler CitraLacquerSampler { Texture=CitraLacquerSample; AddressU=MIRROR; AddressV=MIRROR; };
float3 LacquerDesk(float2 pixel,float2 size,float2 lo,float2 hi,float k) {
    // Tile the actual finish at isotropic pixel density, excluding the sample's top lip.
    float2 tile=1.0-abs(frac(pixel/(2.0*float2(376,112)*max(0.85,k*0.72)))*2.0-1.0);
    float3 finish=tex2D(CitraLacquerSampler,(float2(2,44)+tile*float2(376,112))/float2(380,174)).rgb;
    float2 light=(pixel/size-float2(0.25,0.15))*float2(1.1,1.0);
    float satin=0.91+0.20*exp(-2.8*dot(light,light));
    float contact=max(0.0,ShellDistance(pixel-k*float2(1.5,3),lo,hi,66*k))/k;
    float shadow=max(0.0,ShellDistance(pixel-k*float2(7,15),lo,hi,66*k))/k;
    return 0.65*finish*satin*(1.0-0.32*exp(-contact/3.5))*
           (1.0-0.52*exp(-shadow*shadow/(2.0*18.0*18.0)));
}
float4 RenderSideShell(float4 pos : SV_Position, float2 uv : TEXCOORD) : SV_Target {
    float2 bufferSize = float2(BUFFER_WIDTH, BUFFER_HEIGHT);
    float2 canvas = float2(1628,916);
    const float left = 56, divider = 856, right = 932, edge = 1572;
    const float top = 207, bottom = 687;
    // Match MaxRectangle and integer centering in Citra's SideScreen layout.
    float totalW = min(bufferSize.x,bufferSize.y*3.0);
    float2 total = floor(float2(totalW,totalW/3.0)+0.5);
    float2 origin = floor((bufferSize-total)*0.5);
    float mainW = min(total.x,total.y*400.0/240.0);
    float touchW = min(total.x,total.y*320.0/240.0);
    float2 mainSize = floor(float2(mainW,mainW*240.0/400.0)+0.5);
    float2 touchSize = floor(float2(touchW,touchW*240.0/320.0)+0.5);
    float2 touchOrigin = origin+float2(mainSize.x,floor((mainSize.y-touchSize.y)*0.5));
    float2 pixelPos = uv*bufferSize;
    float2 relative = pixelPos-touchOrigin;
    // Five horizontal spans and three vertical spans. The two cutouts have
    // separate widths. All four frame caps and the bridge use one physical scale.
    float k = touchSize.y/527.0;
    // Fit the entire main LCD between its native left edge and the narrow bridge.
    float gap = min(18.0*k,mainSize.x*0.05);
    float leftEnd = touchOrigin.x-gap;
    float leftStart = origin.x;
    float bodyLeft = leftStart-80.0*k;
    float rightEnd = touchOrigin.x+touchSize.x;
    float bodyRight = rightEnd+79.0*k;
    float bodyTop = touchOrigin.y-89.0*k;
    const float railScale=0.45;
    const float logoScale=0.56;
    float bodyBottom = touchOrigin.y+touchSize.y+177.0*k*railScale;
    float2 silhouetteMin=float2(bodyLeft+16*k,bodyTop+20*k);
    float2 silhouetteMax=float2(bodyRight-16*k,bodyBottom-24*k*railScale);
    if (pixelPos.x<bodyLeft || pixelPos.x>=bodyRight || pixelPos.y<bodyTop || pixelPos.y>=bodyBottom)
        return float4(LacquerDesk(pixelPos,bufferSize,silhouetteMin,silhouetteMax,k),1);
    float x = pixelPos.x;
    float y = (pixelPos.y-bodyTop)/k;
    if(y>616.0) {
        // Keep the emboss isotropic, and take extra height out of the plain bands.
        float v=y-616.0;
        float railHeight=177.0*railScale;
        float center=84.0*railScale;
        float halfLogo=25.0*logoScale;
        if(v<center-halfLogo) y=lerp(616.0,675.0,v/(center-halfLogo));
        else if(v<center+halfLogo) y=675.0+(v-center+halfLogo)/logoScale;
        else y=lerp(725.0,793.0,(v-center-halfLogo)/(railHeight-center-halfLogo));
    }
    bool upper = x < (leftEnd+touchOrigin.x)*0.5;
    float panelLeft = upper ? leftStart : touchOrigin.x;
    float panelWidth = upper ? leftEnd-leftStart : touchSize.x;
    float2 panelSize=float2(panelWidth,touchSize.y);
    float2 panelOrigin=float2(panelLeft,touchOrigin.y);
    float glassInset=panelWidth*0.031;
    if(upper){
        float width=min(panelWidth-2*glassInset,(touchSize.y-2*glassInset)*400/240);
        float2 active=float2(width,width*240/400);
        panelOrigin+=(panelSize-active)*0.5;
        panelSize=active;
    }
    float2 local=(pixelPos-panelOrigin)/panelSize;
    // Keep the aperture radius circular in output pixels on both displays.
    float radius=20.0*k;
    float2 apertureLo=float2(panelLeft,touchOrigin.y);
    float2 apertureHi=apertureLo+float2(panelWidth,touchSize.y);
    float dist=ShellDistance(pixelPos,apertureLo,apertureHi,radius);
    bool insideTouch=!upper && all(relative>=0) && all(relative<touchSize);
    if(insideTouch && dist < -1.0)
        return float4(ShadeTouch(tex2D(SideNative,uv).rgb,relative/touchSize),1);
    if(upper && all(local>=0) && all(local<1))
        return float4(PanelColor(true,local),1);
    float u;
    if (x < leftStart) u = (x-bodyLeft)/k;
    else if (x < leftEnd) u = 80.0+(x-leftStart)*1049.0/(leftEnd-leftStart);
    else if (x < touchOrigin.x) u = 1129.0+(x-leftEnd)*82.0/max(gap,0.001);
    else if (x < rightEnd) u = 1211.0+(x-touchOrigin.x)*693.0/touchSize.x;
    else u = 1904.0+(x-rightEnd)/k;

    // Lower rail: pin the embossed wordmark to the visible center, retaining
    // its scale; stretch only the plain plastic on either side. Lock the end caps.
    float markCenter=(max(bodyLeft,0.0)+min(bodyRight,bufferSize.x))*0.5;
    float ml=markCenter-195.0*k*logoScale, mr=markCenter+195.0*k*logoScale;
    float rail=u;
    if (x>=leftStart && x<ml) rail=lerp(80,796.5,(x-leftStart)/(ml-leftStart));
    else if (x>=ml && x<mr) rail=796.5+(x-ml)/(k*logoScale);
    else if (x>=mr && x<rightEnd) rail=lerp(1186.5,1904,(x-mr)/(rightEnd-mr));
    u=lerp(u,rail,smoothstep(640.0,674.0,y));
    float3 shell=tex2D(CitraSideShellSampler,float2(u/1983.0,y/793.0)).rgb;
    if (y>672.0 && y<728.0 && u>790.0 && u<1193.0) {
        float blend=smoothstep(790,796,u)*(1-smoothstep(1187,1193,u))*smoothstep(672,675,y)*(1-smoothstep(725,728,y));
        float3 base=tex2D(CitraSideShellSampler,float2((397.0+u-790.0)/1983.0,y/793.0)).rgb;
        float2 markUV=(float2(u,y)-float2(796.5,674.8))/float2(390,50.4);
        float ink=tex2D(MarkSampler,markUV).r;
        float lip=tex2D(MarkSampler,markUV-float2(1.5/390,1.5/50.4)).r;
        shell=lerp(shell,base*(1.0-0.63*ink)+0.14*saturate(lip-ink),blend);
    }
    if(upper){
        float2 margin=(float2(panelWidth,touchSize.y)-panelSize)*0.5/panelSize;
        shell=LargeGlass(local,margin,margin.y,shell);
    }
    if(insideTouch)
        shell=ShadeTouch(tex2D(SideNative,uv).rgb,relative/touchSize);
    // A single material coordinate field crosses both shoulders of the bridge.
    float2 depth=min(pixelPos-apertureLo,apertureHi-pixelPos)/k;
    float2 tile=step((apertureLo+apertureHi)*0.5,pixelPos);
    float bridgeX=(pixelPos.x-(leftEnd+touchOrigin.x)*0.5)/k;
    float across=1-smoothstep(32.0,125.0,abs(bridgeX));
    float cornerZone=(1-smoothstep(22.0,50.0,abs(depth.x)))*
                     (1-smoothstep(22.0,48.0,abs(depth.y)));
    float blend=max(cornerZone,across*smoothstep(25.0,62.0,y))*(1-smoothstep(635.0,670.0,y));
    if(blend>0 && dist>=-0.5){
        float gx=600.0+bridgeX;
        if(abs(bridgeX)>128.0) gx=620.0+depth.x;
        // Mirror the original finish into the upright. Never sample a black
        // opening or squeeze the 82-texel source bridge into the narrow divider.
        float topY=75.0-abs(y-75.0);
        topY=52.0+23.0*(1-abs(2*frac((topY-52.0)/46.0)-1));
        float bottomY=632.0+abs(y-632.0);
        bottomY=632.0+31.0*(1-abs(2*frac((bottomY-632.0)/62.0)-1));
        float3 topFinish=tex2D(CitraSideShellSampler,float2(gx,topY)/float2(1983,793)).rgb;
        float3 bottomFinish=tex2D(CitraSideShellSampler,float2(gx,bottomY)/float2(1983,793)).rgb;
        float3 finish=lerp(topFinish,bottomFinish,smoothstep(210.0,490.0,y));
        float2 n=max(20.0-depth,0.0);
        float vertical=n.y/max(length(n),0.001);
        float d=max(dist/k,0.0);
        float relief=exp(-0.8*d);
        finish*=1.0-0.65*relief;
        finish+=tile.y*vertical*0.18*exp(-2.2*(d-1.05)*(d-1.05));
        shell=lerp(shell,finish,blend*saturate(dist+0.5));
    }
    // Replace the black surround baked into the PNG up to its rounded silhouette.
    float outline=ShellDistance(float2(u,y),float2(16,20),float2(1967,769),72);
    if(outline>-3.0) {
        float3 desk=LacquerDesk(pixelPos,bufferSize,silhouetteMin,silhouetteMax,k);
        shell=lerp(shell,desk,smoothstep(-3.0,0.5,outline));
    }
    return float4(shell,1);
}
technique CitraSideShell {
    pass { VertexShader = PostProcessVS; PixelShader = RenderSideShell; }
}
