#include "ReShadeUI.fxh"
#include "ReShade.fxh"

////////////////////////////////////////
/////////////高斯模糊参数///////////////
//////////////////////////////////////

uniform int GaussianBlurRadius < __UNIFORM_SLIDER_INT1
	ui_min = 0; ui_max = 4;
	ui_tooltip = "[0|1|2|3|4] Adjusts the blur radius. Higher values increase the radius";
	ui_label = "高斯模糊半径";
	ui_category = "屏幕反射柔化设置";
> = 2;

uniform float GaussianBlurOffset < __UNIFORM_SLIDER_FLOAT1
	ui_min = 0.00; ui_max = 3.00;
	ui_tooltip = "Additional adjustment for the blur radius. Values less than 1.00 will reduce the radius.";
	ui_label = "高斯模糊偏移量";
	ui_category = "屏幕反射柔化设置";
> = 1.00;

uniform float GaussianBlurStrength < __UNIFORM_SLIDER_FLOAT1
	ui_min = 0.00; ui_max = 1.00;
	ui_tooltip = "Adjusts the strength of the effect.";
	ui_label = "高斯模糊强度";
	ui_category = "屏幕反射柔化设置";
> = 1.000;

uniform float Exposure < __UNIFORM_SLIDER_FLOAT1
	ui_min = -1.0; ui_max = 1.0;
	ui_label = "高斯模糊曝光度";
	ui_tooltip = "调整曝光";
	ui_category = "屏幕反射柔化设置";
> = 0.0;

uniform float Saturation < __UNIFORM_SLIDER_FLOAT1
	ui_min = -1.0; ui_max = 1.0;
	ui_label = "高斯模糊饱和度";
	ui_tooltip = "调整饱和度";
	ui_category = "屏幕反射柔化设置";
> = 0.0;

uniform float Bleach < __UNIFORM_SLIDER_FLOAT1
	ui_min = 0.0; ui_max = 1.0;
	ui_label = "高斯模糊漂白";
	ui_tooltip = "阴影变亮，颜色变淡";
	ui_category = "屏幕反射柔化设置";
> = 0.0;

////////////////////////////////////////
/////////////高斯模糊参数结束///////////
//////////////////////////////////////

#define screen_size float2(ReShade::ScreenSize.x, ReShade::ScreenSize.x * (9.0 / 16.0))
#define inp_video_size int2(0, 0)
static const float arts_ratio = 16.0f / 9.0f;	// 16:9 art files

sampler SamplerColor{
	Texture = ReShade::BackBufferTex;	AddressU = MIRROR;	AddressV = MIRROR;
};

texture GaussianBlurTex  { Width = BUFFER_WIDTH ; Height = BUFFER_HEIGHT ; Format = RGBA8; };
sampler GaussianBlurSampler { Texture = GaussianBlurTex; 
	AddressU = MIRROR;
	AddressV = MIRROR;
};

texture GaussianBlurTex1  { Width = BUFFER_WIDTH ; Height = BUFFER_HEIGHT ; Format = RGBA8; };
sampler GaussianBlurSampler1 { Texture = GaussianBlurTex1; 
	AddressU = MIRROR;
	AddressV = MIRROR;
};


float3 MirrorBorderPS(float4 pos : SV_Position, float2 texCoord : TEXCOORD) : SV_Target
{
	const float aspectRatioInv = 1.0 / BUFFER_ASPECT_RATIO;
	float2 sphCoord = texCoord*2.0 -1.0;

	sphCoord.y *= aspectRatioInv;
	sphCoord *= clamp(1.134, 0.5, 2.0);
	sphCoord.y *= BUFFER_ASPECT_RATIO;

	float borderMask;
	borderMask = max(abs(sphCoord.x), abs(sphCoord.y)) -1.0;
	borderMask = clamp(borderMask/fwidth(borderMask), 0.0, 1.0);

	sphCoord = sphCoord*0.5 +0.5;

	float3 display = tex2D(SamplerColor, sphCoord).rgb;
	float3 displayColor;
	
	displayColor = tex2D(GaussianBlurSampler1, sphCoord).rgb;
	float4 BorderColor = float4(0.0, 0.0, 0.0, 0.0);
	display = lerp(display,	lerp(displayColor, BorderColor.rgb, BorderColor.a), borderMask);
	
	return display;
}


////////////////////////////////////////
/////////////高斯模糊效果///////////////
//////////////////////////////////////
float3 GaussianBlurFinal(in float4 pos : SV_Position, in float2 texcoord : TEXCOORD) : COLOR
{

float3 color = tex2D(GaussianBlurSampler, texcoord).rgb;

if(GaussianBlurRadius == 0)	
{
	float offset[4] = { 0.0, 1.1824255238, 3.0293122308, 5.0040701377 };
	float weight[4] = { 0.39894, 0.2959599993, 0.0045656525, 0.00000149278686458842 };
	
	color *= weight[0];
	
	[loop]
	for(int i = 1; i < 4; ++i)
	{
		color += tex2D(GaussianBlurSampler, texcoord + float2(0.0, offset[i] * BUFFER_PIXEL_SIZE.y) * GaussianBlurOffset).rgb * weight[i];
		color += tex2D(GaussianBlurSampler, texcoord - float2(0.0, offset[i] * BUFFER_PIXEL_SIZE.y) * GaussianBlurOffset).rgb * weight[i];
	}
}	

if(GaussianBlurRadius == 1)	
{
	float offset[6] = { 0.0, 1.4584295168, 3.40398480678, 5.3518057801, 7.302940716, 9.2581597095 };
	float weight[6] = { 0.13298, 0.23227575, 0.1353261595, 0.0511557427, 0.01253922, 0.0019913644 };
	
	color *= weight[0];
	
	[loop]
	for(int i = 1; i < 6; ++i)
	{
		color += tex2D(GaussianBlurSampler, texcoord + float2(0.0, offset[i] * BUFFER_PIXEL_SIZE.y) * GaussianBlurOffset).rgb * weight[i];
		color += tex2D(GaussianBlurSampler, texcoord - float2(0.0, offset[i] * BUFFER_PIXEL_SIZE.y) * GaussianBlurOffset).rgb * weight[i];
	}
}	

if(GaussianBlurRadius == 2)	
{
	float offset[11] = { 0.0, 1.4895848401, 3.4757135714, 5.4618796741, 7.4481042327, 9.4344079746, 11.420811147, 13.4073334, 15.3939936778, 17.3808101174, 19.3677999584 };
	float weight[11] = { 0.06649, 0.1284697563, 0.111918249, 0.0873132676, 0.0610011113, 0.0381655709, 0.0213835661, 0.0107290241, 0.0048206869, 0.0019396469, 0.0006988718 };
	
	color *= weight[0];
	
	[loop]
	for(int i = 1; i < 11; ++i)
	{
		color += tex2D(GaussianBlurSampler, texcoord + float2(0.0, offset[i] * BUFFER_PIXEL_SIZE.y) * GaussianBlurOffset).rgb * weight[i];
		color += tex2D(GaussianBlurSampler, texcoord - float2(0.0, offset[i] * BUFFER_PIXEL_SIZE.y) * GaussianBlurOffset).rgb * weight[i];
	}
}	

if(GaussianBlurRadius == 3)	
{
	float offset[15] = { 0.0, 1.4953705027, 3.4891992113, 5.4830312105, 7.4768683759, 9.4707125766, 11.4645656736, 13.4584295168, 15.4523059431, 17.4461967743, 19.4401038149, 21.43402885, 23.4279736431, 25.4219399344, 27.4159294386 };
	float weight[15] = { 0.0443266667, 0.0872994708, 0.0820892038, 0.0734818355, 0.0626171681, 0.0507956191, 0.0392263968, 0.0288369812, 0.0201808877, 0.0134446557, 0.0085266392, 0.0051478359, 0.0029586248, 0.0016187257, 0.0008430913 };
	
	color *= weight[0];
	
	[loop]
	for(int i = 1; i < 15; ++i)
	{
		color += tex2D(GaussianBlurSampler, texcoord + float2(0.0, offset[i] * BUFFER_PIXEL_SIZE.y) * GaussianBlurOffset).rgb * weight[i];
		color += tex2D(GaussianBlurSampler, texcoord - float2(0.0, offset[i] * BUFFER_PIXEL_SIZE.y) * GaussianBlurOffset).rgb * weight[i];
	}
}

if(GaussianBlurRadius == 4)	
{
	float offset[18] = { 0.0, 1.4953705027, 3.4891992113, 5.4830312105, 7.4768683759, 9.4707125766, 11.4645656736, 13.4584295168, 15.4523059431, 17.4461967743, 19.4661974725, 21.4627427973, 23.4592916956, 25.455844494, 27.4524015179, 29.4489630909, 31.445529535, 33.4421011704 };
	float weight[18] = { 0.033245, 0.0659162217, 0.0636705814, 0.0598194658, 0.0546642566, 0.0485871646, 0.0420045997, 0.0353207015, 0.0288880982, 0.0229808311, 0.0177815511, 0.013382297, 0.0097960001, 0.0069746748, 0.0048301008, 0.0032534598, 0.0021315311, 0.0013582974 };
	
	color *= weight[0];
	
	[loop]
	for(int i = 1; i < 18; ++i)
	{
		color += tex2D(GaussianBlurSampler, texcoord + float2(0.0, offset[i] * BUFFER_PIXEL_SIZE.y) * GaussianBlurOffset).rgb * weight[i];
		color += tex2D(GaussianBlurSampler, texcoord - float2(0.0, offset[i] * BUFFER_PIXEL_SIZE.y) * GaussianBlurOffset).rgb * weight[i];
	}
}		

	float3 orig = tex2D(ReShade::BackBuffer, texcoord).rgb;
	orig = lerp(orig, color, GaussianBlurStrength);
	color = saturate(orig);

	color *= pow(2.0f, Exposure); // Exposure
	const float3 coefLuma = float3(0.2126, 0.7152, 0.0722);
	float lum = dot(coefLuma, color);
	float L = saturate(10.0 * (lum - 0.45));
	float3 A2 = Bleach * color;
	float3 result1 = 2.0f * color * lum;
	float3 result2 = 1.0f - 2.0f * (1.0f - lum) * (1.0f - color);
	float3 newColor = lerp(result1, result2, L);
	float3 mixRGB = A2 * newColor;
	color += ((1.0f - A2) * mixRGB);
	float3 middlegray = dot(color, (1.0 / 3.0));
	float3 diffcolor = color - middlegray;
	color = (color + diffcolor * Saturation) / (1 + (diffcolor * Saturation)); // Saturation

	return color;

}

float3 GaussianBlur1(in float4 pos : SV_Position, in float2 texcoord : TEXCOORD) : COLOR
{

float3 color = tex2D(ReShade::BackBuffer, texcoord).rgb;

if(GaussianBlurRadius == 0)	
{
	float offset[4] = { 0.0, 1.1824255238, 3.0293122308, 5.0040701377 };
	float weight[4] = { 0.39894, 0.2959599993, 0.0045656525, 0.00000149278686458842 };
	
	color *= weight[0];
	
	[loop]
	for(int i = 1; i < 4; ++i)
	{
		color += tex2D(ReShade::BackBuffer, texcoord + float2(offset[i] * BUFFER_PIXEL_SIZE.x, 0.0) * GaussianBlurOffset).rgb * weight[i];
		color += tex2D(ReShade::BackBuffer, texcoord - float2(offset[i] * BUFFER_PIXEL_SIZE.x, 0.0) * GaussianBlurOffset).rgb * weight[i];
	}
}	

if(GaussianBlurRadius == 1)	
{
	float offset[6] = { 0.0, 1.4584295168, 3.40398480678, 5.3518057801, 7.302940716, 9.2581597095 };
	float weight[6] = { 0.13298, 0.23227575, 0.1353261595, 0.0511557427, 0.01253922, 0.0019913644 };
	
	color *= weight[0];
	
	[loop]
	for(int i = 1; i < 6; ++i)
	{
		color += tex2D(ReShade::BackBuffer, texcoord + float2(offset[i] * BUFFER_PIXEL_SIZE.x, 0.0) * GaussianBlurOffset).rgb * weight[i];
		color += tex2D(ReShade::BackBuffer, texcoord - float2(offset[i] * BUFFER_PIXEL_SIZE.x, 0.0) * GaussianBlurOffset).rgb * weight[i];
	}
}	

if(GaussianBlurRadius == 2)	
{
	float offset[11] = { 0.0, 1.4895848401, 3.4757135714, 5.4618796741, 7.4481042327, 9.4344079746, 11.420811147, 13.4073334, 15.3939936778, 17.3808101174, 19.3677999584 };
	float weight[11] = { 0.06649, 0.1284697563, 0.111918249, 0.0873132676, 0.0610011113, 0.0381655709, 0.0213835661, 0.0107290241, 0.0048206869, 0.0019396469, 0.0006988718 };
	
	color *= weight[0];
	
	[loop]
	for(int i = 1; i < 11; ++i)
	{
		color += tex2D(ReShade::BackBuffer, texcoord + float2(offset[i] * BUFFER_PIXEL_SIZE.x, 0.0) * GaussianBlurOffset).rgb * weight[i];
		color += tex2D(ReShade::BackBuffer, texcoord - float2(offset[i] * BUFFER_PIXEL_SIZE.x, 0.0) * GaussianBlurOffset).rgb * weight[i];
	}
}	

if(GaussianBlurRadius == 3)	
{
	float offset[15] = { 0.0, 1.4953705027, 3.4891992113, 5.4830312105, 7.4768683759, 9.4707125766, 11.4645656736, 13.4584295168, 15.4523059431, 17.4461967743, 19.4401038149, 21.43402885, 23.4279736431, 25.4219399344, 27.4159294386 };
	float weight[15] = { 0.0443266667, 0.0872994708, 0.0820892038, 0.0734818355, 0.0626171681, 0.0507956191, 0.0392263968, 0.0288369812, 0.0201808877, 0.0134446557, 0.0085266392, 0.0051478359, 0.0029586248, 0.0016187257, 0.0008430913 };
	
	color *= weight[0];
	
	[loop]
	for(int i = 1; i < 15; ++i)
	{
		color += tex2D(ReShade::BackBuffer, texcoord + float2(offset[i] * BUFFER_PIXEL_SIZE.x, 0.0) * GaussianBlurOffset).rgb * weight[i];
		color += tex2D(ReShade::BackBuffer, texcoord - float2(offset[i] * BUFFER_PIXEL_SIZE.x, 0.0) * GaussianBlurOffset).rgb * weight[i];
	}
}	

if(GaussianBlurRadius == 4)	
{
	float offset[18] = { 0.0, 1.4953705027, 3.4891992113, 5.4830312105, 7.4768683759, 9.4707125766, 11.4645656736, 13.4584295168, 15.4523059431, 17.4461967743, 19.4661974725, 21.4627427973, 23.4592916956, 25.455844494, 27.4524015179, 29.4489630909, 31.445529535, 33.4421011704 };
	float weight[18] = { 0.033245, 0.0659162217, 0.0636705814, 0.0598194658, 0.0546642566, 0.0485871646, 0.0420045997, 0.0353207015, 0.0288880982, 0.0229808311, 0.0177815511, 0.013382297, 0.0097960001, 0.0069746748, 0.0048301008, 0.0032534598, 0.0021315311, 0.0013582974 };
	
	color *= weight[0];
	
	[loop]
	for(int i = 1; i < 18; ++i)
	{
		color += tex2D(ReShade::BackBuffer, texcoord + float2(offset[i] * BUFFER_PIXEL_SIZE.x, 0.0) * GaussianBlurOffset).rgb * weight[i];
		color += tex2D(ReShade::BackBuffer, texcoord - float2(offset[i] * BUFFER_PIXEL_SIZE.x, 0.0) * GaussianBlurOffset).rgb * weight[i];
	}
}

	return saturate(color);
}
////////////////////////////////////////
/////////////高斯模糊效果结束///////////
//////////////////////////////////////

	  //////////////
	 /// SHADER ///
	//////////////

float StretchRatio()
{
	float stretch_ratio = screen_size.x / screen_size.y;
	return stretch_ratio;
}

float2 VideoSize()
{
	float stretch_ratio = StretchRatio();
	float2 video_size = inp_video_size;
	video_size = float2(screen_size.x, screen_size.x / stretch_ratio);
	return video_size;
}


float ScreenRatio()
{
	return screen_size.x / screen_size.y;
}

float GameRatio()
{
	float2 video_size = VideoSize();
	return video_size.x / video_size.y;
}

float2 F_Ratio()
{
	float game_ratio = GameRatio();
	float screen_ratio = ScreenRatio();
	return float2(1.0, screen_ratio * game_ratio);	// No adjustement over vertical axis 
}

float2 DisplaySize()
{
	float2 ratio = F_Ratio();

	return screen_size / ratio;
}

float2 HStarts()
{
	float2 HS = float2(0.0, 100.0);
	return HS;
}

float2 VStarts()
{
	float2 VS = float2(0.0, 100.0);
	return VS;
}

float2 OverScanSize()
{
	float2 OS = float2(83.9, 88.2);
	return OS;
}

float2 SrcOffsets()
{
	float2 SO = float2(12.77, -2.25);
	return SO;
}

float2 HStart()
{
	float2 display_size = DisplaySize();
	float2 h_starts = HStarts();
	return float2(h_starts.x * display_size.x / 100.0f, h_starts.y * display_size.x / 100.0f);
}

float2 VStart()
{
	float2 display_size = DisplaySize();
	float2 v_starts = VStarts();
	return float2(v_starts.x * display_size.y / 100.0f, v_starts.y * display_size.y / 100.0f);
}

float2 DimXY(float2 xy)
{
	float2 h_start = HStart();
	float2 v_start = VStart();
	float2 display_size = DisplaySize();
	float2 src_offsets = SrcOffsets();

	float2 src_offset = src_offsets * display_size / (100.0f, 100.0f);
	float2 overscan = OverScanSize();

	xy = (xy - (0.5f, 0.5f)) / ( overscan / (100.0f, 100.0f)) + (0.5f, 0.5f);	// Overscan is useful even without curvature;
	xy.x = (xy.x * (h_start.y - h_start.x) + h_start.x + src_offset.x) / display_size.x;
	xy.y = (xy.y * (v_start.y - v_start.x) + v_start.x + src_offset.y) / display_size.y;
	return xy;
}


float3 AspectRatioPS_Pass2(float4 pos : SV_Position, float2 coord : TEXCOORD) : SV_Target
{
	coord = DimXY(coord);
	return tex2D(ReShade::BackBuffer, coord).rgb;
}

	  ///////////////
	 /// DISPLAY ///
	///////////////

technique AspectRatioPS_Pass2_S
<
	ui_label = "镜像边框3DS专用版";
>
{
	pass Blur1
	{
		VertexShader = PostProcessVS;
		PixelShader = GaussianBlur1;
		RenderTarget = GaussianBlurTex;
	}
	pass BlurFinal
	{
		VertexShader = PostProcessVS;
		PixelShader = GaussianBlurFinal;
		RenderTarget = GaussianBlurTex1;
	}
	pass MirrorBorder
	{
		VertexShader = PostProcessVS;
		PixelShader = MirrorBorderPS;
	}
	pass
	{
		VertexShader = PostProcessVS;
		PixelShader = AspectRatioPS_Pass2;
	}
}
