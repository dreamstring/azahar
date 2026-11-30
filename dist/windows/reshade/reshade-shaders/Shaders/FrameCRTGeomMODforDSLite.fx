#include "ReShade.fxh"

/* COMPATIBILITY
   - HLSL compilers
   - Cg   compilers
*/


/* 
	CRTGeomMOD v3.2 (2020-16-04) Shader customized and enhanced by Ducon2016 and Houb
	http://www.emuline.org/topic/1420-shader-crt-multifonction-kick-ass-looking-games/
*/


/*
    CRT-interlaced

    Copyright (C) 2010-2012 cgwg, Themaister and DOLLS

    This program is free software; you can redistribute it and/or modify it
    under the terms of the GNU General Public License as published by the Free
    Software Foundation; either version 2 of the License, or (at your option)
    any later version.

    (cgwg gave their consent to have the original version of this shader
    distributed under the GPL in this message:

        http://board.byuu.org/viewtopic.php?p=26075#p26075

        "Feel free to distribute my shaders under the GPL. After all, the
        barrel distortion code was taken from the Curvature shader, which is
        under the GPL."
    )
	This shader variant is pre-configured with screen curvature
*/

uniform int bezel_Scale_style <
	ui_type = "combo";
	ui_items = " 默认 \0 混合屏幕 \0 大屏屏幕 \0";
	ui_label = "屏幕类型";
	ui_tooltip = "根据屏幕类型调整显示的位置和大小";
> = 1;

uniform bool USE_BEZEL <
	ui_label = "启用挡板图案";
	ui_tooltip = "激活CRT效果时，在画面前端添加全局挡板/覆盖纹理";
	ui_category_closed = true;
> = false;

uniform bool CRT_EFFECT <
	ui_label = "CRT效果";
	ui_tooltip = "启用或不启用CRT效果";
> = true;

uniform int aperture_type <
	ui_type = "combo";
	ui_items = "模拟Aperture（绿色/洋红色） \0 1x1点阵遮罩纹理 \0 2x2点阵遮罩纹理 \0";
	ui_label = "光圈遮罩类型";
	ui_category = "CRT效果高级设置";
	ui_category_closed = true;
> = 0;

uniform float2 texture_size <
	ui_type = "inp";
	ui_label = "设置采样分辨率X/Y（像素）";
	ui_tooltip = "这是用于构建扫描线效果的游戏原生低分辨率（0.0=未定义）";
	ui_category = "CRT效果高级设置";
> = float2(0.0, 0.0);

uniform float2 buffer_offset <
	ui_type = "drag";
	ui_min = -5.0f;
	ui_max = 5.0f;
	ui_step = 0.1f;
	ui_label = "X/Y轴偏移量（像素）";
	ui_tooltip = "允许在效果上设置一个小的偏移量，使其与游戏纹理完美匹配";
	ui_category = "CRT效果高级设置";
> = float2(0.0, 0.0);

uniform float dotmask <
	ui_type = "drag";
	ui_min = 0.0f;
	ui_max = 0.9f;
	ui_step = 0.01f;
	ui_label = "像素点遮罩强度";
	ui_category = "CRT效果高级设置";
> = 0.33f;

uniform float sharper <
	ui_type = "slider";
	ui_min = 1.0f;
	ui_max = 4.0f;
	ui_step = 0.1f;
	ui_label = "锐度";
	ui_category = "CRT效果高级设置";
> = 2.0f;

uniform bool VERTICAL_SCANLINES <
	ui_label = "垂直扫描线";
	ui_tooltip = "在不旋转显示器的情况下获取垂直扫描线";
	ui_category = "CRT效果高级设置";
> = false;

uniform bool OVERSAMPLE <
	ui_label = "过采样";
	ui_tooltip = "启用滤波面3倍过采样,改善扫描线+曲率引起的莫尔效应";
	ui_category = "CRT效果高级设置";
> = true;

uniform float ovs_boost <
	ui_type = "slider";
	ui_min = 1.0f;
	ui_max = 6.0f;
	ui_step = 0.01f;
	ui_label = "过采样强度";
	ui_tooltip = "试图进一步减少莫尔效应，但会破坏像素比例";
	ui_category = "CRT效果高级设置";
> = 1.0f;

uniform float lum <
	ui_type = "slider";
	ui_min = 0.01f;
	ui_max = 1.0f;
	ui_step = 0.01f;
	ui_label = "亮度增强";
	ui_category = "CRT效果高级设置";
> = 0.88f;

uniform float CRTgamma <
	ui_type = "slider";
	ui_min  = 0.1f;
	ui_max = 5.0f;
	ui_step = 0.01f;
	ui_label = "伽马输入";
	ui_category = "CRT效果高级设置";
> = 2.4f;

uniform float monitorgamma <
	ui_type = "slider";
	ui_min = 0.1f;
	ui_max = 5.0f;
	ui_step = 0.01f;
	ui_label = "伽马输出";
	ui_category = "CRT效果高级设置";
> = 2.2f;

uniform bool USECA <
	ui_label = "启用色差效果";
	ui_tooltip = "启用滤波面3倍过采样,改善扫描线+曲率引起的莫尔效应";
	ui_category = "CRT效果高级设置";
> = false;

uniform float2 CAShift <
	ui_type = "drag";
	ui_min = -10; ui_max = 10;
	ui_label = "CA偏移量";
	ui_tooltip = "以（X,Y）像素为距离，偏移颜色分量。 对于比较模糊的外观，请尝试半像素（0.5）数值。";
	ui_category = "CRT效果高级设置";
> = float2(2.5, -0.5);

uniform float CAStrength <
	ui_type = "drag";
	ui_min = 0.0; ui_max = 1.0;
	ui_label = "CA效果强度";
	ui_category = "CRT效果高级设置";
> = 0.5;

uniform bool BLOOM <
	ui_label = "Bloom泛光效果";
	ui_tooltip = "启用Bloom泛光效果";
	ui_category = "Bloom泛光效果高级设置";
	ui_category_closed = true;
> = true;

uniform float BloomBlurOffset <
	ui_type = "slider";
	ui_min = 1.0f;
	ui_max = 2.0f;
	ui_step = 0.01f;
	ui_label = "泛光模糊偏移量";
	ui_tooltip = "模糊半径的额外调整。小于1.00的值将减小半径.";
	ui_category = "Bloom泛光效果高级设置";
	ui_category_closed = true;
> = 1.6f;

uniform float BloomStrength <
	ui_type = "slider";
	ui_min = 0.0f;
	ui_max = 1.0f;
	ui_step = 0.01f;
	ui_label = "泛光强度";
	ui_tooltip = "调整效果的强度。";
	ui_category = "Bloom泛光效果高级设置";
> = 0.16f;

uniform float BloomContrast <
	ui_type = "slider";
	ui_min = 0.00;
	ui_max = 1.00;
	ui_step = 0.01f;
	ui_label = "泛光对比度";
	ui_tooltip = "调整效果的对比度。";
	ui_category = "Bloom泛光效果高级设置";
> = 0.66f;

#include "ReShadeUI.fxh"

////////////////////////////////////////
/////////////高斯模糊参数///////////////
//////////////////////////////////////

uniform bool PASS_THROUGH_BORDERS <
	ui_label = "边界外部画面显示";
	ui_tooltip = "在效果区域外显示原始图形";
> = false;


////////////////////////////////////////
/////////////高斯模糊参数结束///////////
//////////////////////////////////////


#ifndef background_TextureName
	#define background_TextureName "bezel_black3_rf.png"
#endif

texture citra_frame_bezel_texture < source = background_TextureName;  > { Width = BUFFER_WIDTH; Height = BUFFER_HEIGHT; Format = RGBA8; };
sampler bezel_sampler { Texture = citra_frame_bezel_texture; AddressU = BORDER; AddressV = BORDER; AddressW = BORDER; };


texture mask_texture <source="mask.png";> { Width = BUFFER_WIDTH / 2; Height = BUFFER_WIDTH / 2; Format = RGBA8; };
sampler mask_sampler { Texture = mask_texture; AddressU = WRAP; AddressV = WRAP; AddressW = WRAP;
						MagFilter = LINEAR; MinFilter = LINEAR; MipFilter = LINEAR; MinLOD = 0.0f; };

texture mask2x2_texture <source="mask2x2.png";> { Width = BUFFER_WIDTH / 2; Height = BUFFER_WIDTH / 2; Format = RGBA8; };
sampler mask2x2_sampler { Texture = mask2x2_texture; AddressU = WRAP; AddressV = WRAP; AddressW = WRAP;
						MagFilter = LINEAR; MinFilter = LINEAR; MipFilter = LINEAR; MinLOD = 0.0f; };

texture PixelTestTex { Width = 1; Height = 1; Format = RGBA8; };
sampler PixelTestSampler { Texture = PixelTestTex; MagFilter = POINT; MinFilter = POINT; MipFilter = POINT; };

texture BloomBlurTex { Width = BUFFER_WIDTH / 2; Height = BUFFER_HEIGHT / 2; Format = RGBA8; };
sampler BloomBlurSampler { Texture = BloomBlurTex; };

texture BloomBlurTex2 { Width = BUFFER_WIDTH / 2; Height = BUFFER_HEIGHT / 2; Format = RGBA8; };
sampler BloomBlurSampler2 { Texture = BloomBlurTex2; };


#define FIX(c) max(abs(c), 1e-5);
#define PI 3.141592653589
#define TEX2D(c) pow(tex2D(ReShade::BackBuffer, (c)), float4(CRTgamma, CRTgamma, CRTgamma, CRTgamma))
#define screen_size float2(ReShade::ScreenSize.x, ReShade::ScreenSize.x * (9.0 / 16.0))
static const float arts_ratio = 16.0f / 9.0f;	// 16:9 art files


float StretchRatio()
{
	float stretch_ratio = screen_size.x / screen_size.y;
	return stretch_ratio;
}


float2 VideoSize()
{
	float stretch_ratio = StretchRatio();
	int2 inp_video_size = int2(0, 0);
	float2 video_size = inp_video_size;

	// 0 can be set when the video and screen sizes are the same.
	if ((inp_video_size.x == 0) && (inp_video_size.y == 0))	// stretched game
	{
		if (screen_size.x / screen_size.y <= stretch_ratio)
			video_size = float2(screen_size.x, screen_size.x / stretch_ratio);
		else
			video_size = float2(stretch_ratio * screen_size.y, screen_size.y);
	}
	else
	{
		if (inp_video_size.x == 0)
			video_size.x = stretch_ratio * video_size.y;
		if (inp_video_size.y == 0)
			video_size.y = video_size.x / stretch_ratio;
	}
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


float2 ScaleFactor()
{
	float2 video_size = VideoSize();

	return screen_size / video_size;
}


float2 TextureDim()
{
	float2 video_size = VideoSize();
	float2 texture_dim = texture_size;

	// 0 can be set to make the result auto.
	if ((texture_dim.x == 0) && (texture_dim.y == 0))
	{
		texture_dim = screen_size / float2(4.0f, 4.0f);	// why not?? :)
	}
	else
	{
		if (texture_dim.x == 0)
			texture_dim.x = video_size.x / video_size.y * texture_dim.y;
		if (texture_dim.y == 0)
			texture_dim.y = texture_dim.x * video_size.y / video_size.x;
	}
	return texture_dim;
}

float2 BezelScale(int sType)
{
	float2 bc_para = float2(0.0, 100.0);
	if(sType==3||sType==5) bc_para = float2(0.0, 0.0);
	if(sType==4) bc_para = float2(100.0, 100.0);

	switch(bezel_Scale_style)
	{
		case 0:
				if(sType==1) bc_para = float2(0.00, 100.00);
				if(sType==2) bc_para = float2(0.00, 100.00);
				if(sType==3) bc_para = float2(0.0, 0.0);
				if(sType==4) bc_para = float2(100.0, 100.0);
				if(sType==5) bc_para = float2(0.0, 0.0);
			break;

		case 1:
				if(sType==1) bc_para = float2(0.00, 69.30);
				if(sType==4) bc_para = float2(70.4, 100.0);
				if(sType==5) bc_para = float2(21.00, 0.00);
			break; 

		case 2:
				if(sType==1) bc_para = float2(2.40, 76.40);
				if(sType==2) bc_para = float2(13.20, 91.20);
				if(sType==4) bc_para = float2(74.0, 78.0);
				if(sType==5) bc_para = float2(14.32, -2.8);
			break;
	}
	return bc_para;
}

float2 F_Ratio()
{
	float game_ratio = GameRatio();
	float screen_ratio = ScreenRatio();

	if (game_ratio <= screen_ratio)
		return float2(screen_ratio / game_ratio, 1.0);
	else
		return float2(1.0, game_ratio / screen_ratio);

}


float2 AspRatio()
{
	return float2(1.0, 1.0);
}


float2 DisplaySize()
{
	float2 ratio = F_Ratio();

	return screen_size / ratio;
}


float2 HStart()
{
	float2 display_size = DisplaySize();
	float2 h_starts = BezelScale(1);
	return float2(h_starts.x * display_size.x / 100.0f, h_starts.y * display_size.x / 100.0f);
}


float2 VStart()
{
	float2 display_size = DisplaySize();
	float2 v_starts = BezelScale(2);
	return float2(v_starts.x * display_size.y / 100.0f, v_starts.y * display_size.y / 100.0f);
}

float2 ExtUV(float2 uv)
{
	float2 video_size = VideoSize();
	float2 display_size = DisplaySize();
	float2 asp_ratio = AspRatio();
	float2 ratio = F_Ratio();

	float2 ext_uv = uv;
	float2 ext_offset = BezelScale(5) * display_size / (100.0f, 100.0f);

	ext_uv = ((ext_uv - (0.5f, 0.5f)) * screen_size  * asp_ratio / (BezelScale(4) / (100.0f, 100.0f)) + ext_offset) / screen_size + (0.5f, 0.5f);
	ext_uv = ((ext_uv - (0.5f, 0.5f)) * ratio + (0.5f, 0.5f)) * video_size / screen_size;
	return ext_uv;
}


float2 ArtsUV(float2 uv)
{
	float screen_ratio = ScreenRatio();

	return (uv - (0.5f, 0.5f)) * float2(screen_ratio / arts_ratio, 1.0) * (1.0f, 1.0f) + (0.5f, 0.5f);
}


float2 BezelUV(float2 uv)
{
	float screen_ratio = ScreenRatio();
	float2 video_size = VideoSize();
	float game_ratio = GameRatio();
	float2 bezel_uv = ArtsUV(uv) - (0.5f, 0.5f);

	if (game_ratio < screen_ratio)
		return (uv - (0.5f, 0.5f)) * float2(screen_ratio, 1.0f) * (1.0f, 1.0f) / float2(arts_ratio, 1.0f) + (0.5f, 0.5f);
	else
		return (uv - (0.5f, 0.5f)) * float2(game_ratio, 1.0f / screen_ratio) * (1.0f, 1.0f) / float2(arts_ratio, 1.0f / game_ratio) + (0.5f, 0.5f);

	if ((video_size.x / video_size.y) <= screen_ratio)
	{
		if (game_ratio <= screen_ratio)
			bezel_uv *= float2((video_size.x / video_size.y) / game_ratio, 1.0);
		else
			bezel_uv *= float2((video_size.x / video_size.y) / screen_ratio, game_ratio / screen_ratio );
	}
	else
	{
		if (screen_ratio <= game_ratio)
			bezel_uv *= float2(arts_ratio / screen_ratio, game_ratio / (video_size.x / video_size.y) * arts_ratio / screen_ratio);
		else
			bezel_uv *= float2(arts_ratio / game_ratio, screen_ratio / (video_size.x / video_size.y) * arts_ratio / screen_ratio);
	}

	return bezel_uv + (0.5f, 0.5f);
}


bool4 OUTS(float2 uv)
{
	float stretch_ratio = StretchRatio();
	float2 h_start = HStart();
	float2 v_start = VStart();
	float2 asp_ratio = AspRatio();
	float2 display_size = DisplaySize();

	float2 offset_ar = (screen_size - display_size / asp_ratio) / (2.0f, 2.0f);
	float2 offset0_ar = offset_ar;
	float2 h_start_ar = h_start / float2(asp_ratio.x, asp_ratio.x);
	float2 v_start_ar = v_start / float2(asp_ratio.y, asp_ratio.y);

	bool OUT_DISPLAY = false;
	bool OUT_STARTS = false;
	bool OUT_DISPLAY_R = false;
	bool OUT_STARTS_R = false;

	OUT_DISPLAY = true;
	OUT_STARTS = true;
	if ((offset0_ar.y / screen_size.y < uv.y) && (uv.y < (screen_size.y - offset0_ar.y) / screen_size.y))
	{
		if ((offset0_ar.x / screen_size.x < uv.x) && (uv.x < (screen_size.x - offset0_ar.x) / screen_size.x))
		{
			OUT_DISPLAY = false;
			if (((offset_ar.y + v_start_ar.x) / screen_size.y < uv.y) && (uv.y < (offset_ar.y + v_start_ar.y) / screen_size.y))
			{
				if (((offset_ar.x + h_start_ar.x) / screen_size.x < uv.x) && (uv.x < (offset_ar.x + h_start_ar.y) / screen_size.x))
					OUT_STARTS = false;
			}
		}
	}
	return bool4(OUT_DISPLAY, OUT_DISPLAY_R, OUT_STARTS, OUT_STARTS_R);
}


float2 DimUV(float2 uv)
{
	float2 h_start = HStart();
	float2 v_start = VStart();
	float2 display_size = DisplaySize();
	float2 asp_ratio = AspRatio();

	float2 offset = (screen_size - display_size) / (2.0f, 2.0f);
	uv = (uv - (0.5f, 0.5f)) * asp_ratio + (0.5f, 0.5f);
	uv.x = (uv.x * screen_size.x - h_start.x - offset.x) / (h_start.y - h_start.x);
	uv.y = (uv.y * screen_size.y - v_start.x - offset.y) / (v_start.y - v_start.x);
	return uv;
}


float2 DimXY(float2 xy)
{
	float2 h_start = HStart();
	float2 v_start = VStart();
	float2 display_size = DisplaySize();

	float2 src_offset = BezelScale(3) * display_size / (100.0f, 100.0f);

	xy = (xy - (0.5f, 0.5f)) / ((100.0f, 100.0f) / (100.0f, 100.0f)) + (0.5f, 0.5f);	// Overscan is useful even without curvature;
	xy.x = (xy.x * (h_start.y - h_start.x) + h_start.x + src_offset.x) / display_size.x;
	xy.y = (xy.y * (v_start.y - v_start.x) + v_start.x + src_offset.y) / display_size.y;
	return xy;
}


float2 Asp()
{
	float game_ratio = GameRatio();

	return float2(1.0, 1.0f / game_ratio);
}


float fmod(float a, float b)
{
	float c = frac(abs(a / b)) * abs(b);

	return (a < 0) ? -c : c;   /* if ( a < 0 ) c = 0 - c */
}


float corner(float2 xy)
{
	float2 aspect = Asp();

	xy = min(xy, (1.0f, 1.0f) - xy) * aspect;
	float2 cdist = float2(0.003, 0.003);
	xy = (cdist - min(xy, cdist));
	float dist = sqrt(dot(xy, xy));
	return clamp((cdist.x - dist) * 500, 0.0f, 1.0f);
}


float4 scanlineWeights(float distance, float4 color)
{
	// "wid" controls the width of the scanline beam, for each RGB
	// channel The "weights" lines basically specify the formula
	// that gives you the profile of the beam, i.e. the intensity as
	// a function of distance from the vertical center of the
	// scanline. In this case, it is gaussian if width=2, and
	// becomes nongaussian for larger widths. Ideally this should
	// be normalized so that the integral across the beam is
	// independent of its width. That is, for a narrower beam
	// "weights" should have a higher peak at the center of the
	// scanline than for a wider beam.

	float4 wid = 0.3f + 0.1f * pow(color, float4(3.0, 3.0, 3.0, 3.0));
	float4 weights = distance / wid;
	return (lum - 0.3f) * exp(-weights * weights) / wid;
}

float4 PS_CRTGeomMod(float4 vpos : SV_Position, float2 uv : TexCoord) : SV_Target
{
	float2 video_size = VideoSize();
	float2 scale_factor = ScaleFactor();
	float2 texture_dim = TextureDim();
	bool4 OUT_BOOLS = OUTS(uv);
	bool OUT_DISPLAY = OUT_BOOLS.x;
	bool OUT_DISPLAY_R = OUT_BOOLS.y;
	bool OUT_STARTS = OUT_BOOLS.z;
	bool OUT_STARTS_R = OUT_BOOLS.w;

	float2 arts_uv = ArtsUV(uv);
	float2 ext_uv = ExtUV(uv);
	ext_uv = DimXY(ext_uv);

	// Deal with the pixels out of range first
	float4 background = float4(0.0, 0.0, 0.0, 1.0);

	if (OUT_DISPLAY || OUT_DISPLAY_R)
	{
		return background;
	}
	if (OUT_STARTS || OUT_STARTS_R)
	{
		if (PASS_THROUGH_BORDERS)
		{
				return tex2D(ReShade::BackBuffer, ext_uv);
		}
		else
		{
			return background;
		}
	}

	// Here the pixel are in the affected range
	if (!CRT_EFFECT)	// CRT effect OFF
	{
		uv = DimUV(uv);
		float2 xy = uv;
		float cval = corner(xy);
		xy = DimXY(xy);
		float3 mul_res = float3(cval, cval, cval);
		float4 col  = tex2D(ReShade::BackBuffer, xy);
		mul_res *= (col).rgb;
		return float4(mul_res, 1.0);
	}
	else	// CRT effect ON
	{
		float2 sc_texture_size = texture_dim * scale_factor;
		if (!VERTICAL_SCANLINES)
			sc_texture_size *= float2(sharper, 1.0);
		else
			sc_texture_size *= float2(1.0, sharper);
		float2 one = float2(1.0, 1.0) / sc_texture_size;

		uv = DimUV(uv);

		// Texture coordinates of the texel contang the active pixel.
		float2 xy = uv;
		float cval = corner(xy);
		xy = DimXY(xy);

		float2 xy0 = xy;
		xy = xy / scale_factor;

		// Of all the pixels that are mapped onto the texel we are
		// currently rendering, which pixel are we currently rendering?
		float2 ratio_scale = xy * sc_texture_size - (0.5f, 0.5f);
		float2 uv_ratio = frac(ratio_scale);

		// Snap to the center of the underlying texel.
		xy = (floor(ratio_scale) + (0.5f, 0.5f)) / sc_texture_size;
		xy = xy + buffer_offset / video_size;

		// Calculate Lanczos scaling coefficients describing the effect
		// of various neighbour texels in a scanline on the current
		// pixel.
		float4 coeffs = float4(1.0, 1.0, 1.0, 1.0);
		if (!VERTICAL_SCANLINES)
			coeffs = PI * float4(1.0f + uv_ratio.x, uv_ratio.x, 1.0f - uv_ratio.x, 2.0f - uv_ratio.x);
		else
			coeffs = PI * float4(1.0f + uv_ratio.y, uv_ratio.y, 1.0f - uv_ratio.y, 2.0f - uv_ratio.y);

		// Prevent division by zero.
		coeffs = FIX(coeffs);

		// Lanczos2 kernel.
		coeffs = 2.0f * sin(coeffs) * sin(coeffs / 2.0f) / (coeffs * coeffs);

		// Normalize.
		coeffs /= dot(coeffs, float4(1.0, 1.0, 1.0, 1.0));

		// Calculate the effective colour of the current and next
		// scanlines at the horizontal location of the current pixel,
		// using the Lanczos coefficients above.
		float3 mul_res = float3(cval, cval, cval);
		if (!VERTICAL_SCANLINES)
		{
			float4 col  = clamp(mul(coeffs, float4x4(
				TEX2D(xy + float2(-one.x, 0.0)),
				TEX2D(xy),
				TEX2D(xy + float2(one.x, 0.0)),
				TEX2D(xy + float2(2.0f * one.x, 0.0)))),
			0.0f, 1.0f);

			float4 col2 = clamp(mul(coeffs, float4x4(
				TEX2D(xy + float2(-one.x, one.y)),
				TEX2D(xy + float2(0.0, one.y)),
				TEX2D(xy + one),
				TEX2D(xy + float2(2.0f * one.x, one.y)))),
			0.0f, 1.0f);

			// Calculate the influence of the current and next scanlines on
			// the current pixel.
			float4 weights  = scanlineWeights(uv_ratio.y, col);
			float4 weights2 = scanlineWeights(1.0f - uv_ratio.y, col2);

			if (OVERSAMPLE)
			{
				float filter = texture_dim.y / video_size.y;
				uv_ratio.y = uv_ratio.y + ovs_boost * 1.0f / 3.0f * filter;
				weights  = (weights  + scanlineWeights(uv_ratio.y, col)) / 3.0f;
				weights2 = (weights2 + scanlineWeights(abs(1.0f - uv_ratio.y), col2)) / 3.0f;
				uv_ratio.y = uv_ratio.y - ovs_boost * 2.0f / 3.0f * filter;
				weights  = weights  + scanlineWeights(abs(uv_ratio.y), col) / 3.0f;
				weights2 = weights2 + scanlineWeights(abs(1.0f - uv_ratio.y), col2) / 3.0f;
			}
			mul_res *= (col * weights + col2 * weights2).rgb;
		}
		else	// VERTICAL_SCANLINES
		{
			float4 col  = clamp(mul(coeffs, float4x4(
				TEX2D(xy + float2(0.0, -one.y)),
				TEX2D(xy),
				TEX2D(xy + float2(0.0, one.y)),
				TEX2D(xy + float2(0.0, 2.0f * one.y)))),
			0.0f, 1.0f);

			float4 col2 = clamp(mul(coeffs, float4x4(
				TEX2D(xy + float2(one.x, -one.y)),
				TEX2D(xy + float2(one.x, 0.0)),
				TEX2D(xy + one),
				TEX2D(xy + float2(one.x, 2.0f * one.y)))),
			0.0f, 1.0f);

			// Calculate the influence of the current and next scanlines on
			// the current pixel.
			float4 weights  = scanlineWeights(uv_ratio.x, col);
			float4 weights2 = scanlineWeights(1.0f - uv_ratio.x, col2);

			if (OVERSAMPLE)
			{
				float filter = texture_dim.x / video_size.x;
				uv_ratio.x = uv_ratio.x + ovs_boost * 1.0f / 3.0f * filter;
				weights  = (weights  + scanlineWeights(uv_ratio.x, col)) / 3.0f;
				weights2 = (weights2 + scanlineWeights(abs(1.0f - uv_ratio.x), col2)) / 3.0f;
				uv_ratio.x = uv_ratio.x - ovs_boost * 2.0f / 3.0f * filter;
				weights  = weights  + scanlineWeights(abs(uv_ratio.x), col) / 3.0f;
				weights2 = weights2 + scanlineWeights(abs(1.0f - uv_ratio.x), col2) / 3.0f;
			}
			mul_res *= (col * weights + col2 * weights2).rgb;
		}

		// Dot-Mask emulation
		float2 mod_factor = xy0 * texture_dim;
		if (VERTICAL_SCANLINES)
			mod_factor = float2(mod_factor.y, mod_factor.x);
		if (aperture_type == 1 || aperture_type == 2)
		{
			// Mask texture
			float3 mask = float3(1.0, 1.0, 1.0);
			if (aperture_type == 2)
			{
				mod_factor *= float2(0.5, 0.5);
				mask = tex2D(mask2x2_sampler, mod_factor).rgb;
			}
			else
				mask = tex2D(mask_sampler, mod_factor).rgb;
			mul_res *= lerp(float3(1.0, 1.0, 1.0), mask, dotmask * 1.2f);
		}
		else
		{
			// Output pixels are tinted green and delimited magenta.
			float val = 1.0f;
			val = fmod(2.0f * mod_factor.x + 1.0f, 2.0f) - 1.0f;
			val = 2.0f * (abs(val) - 0.5f) + 0.5f;
			mul_res *= lerp(float3(1.0, 1.0f - dotmask, 1.0), float3(1.0f - dotmask, 1.0, 1.0f - dotmask), val);
		}

		// Convert the image gamma for display on our output device.
		mul_res = pow(mul_res, float3(1.0f / monitorgamma, 1.0f / monitorgamma, 1.0f / monitorgamma));

		// Color the texel.

		float3 color, colorInput = mul_res;
		if ((USECA)&&(CRT_EFFECT))
		{
			// Sample the color components
			color.r = tex2D(ReShade::BackBuffer, xy + (ReShade::PixelSize * CAShift)).r;
			color.g = colorInput.g;
			color.b = tex2D(ReShade::BackBuffer, xy - (ReShade::PixelSize * CAShift)).b;
	
			mul_res = lerp(colorInput, color, CAStrength);
		}


		float4 mul_res_bloom = float4(mul_res, 1.0);
		if (BLOOM){
			float4 bloom = tex2D(BloomBlurSampler2, xy);
			mul_res_bloom += pow(bloom * monitorgamma * BloomContrast, BloomContrast) * BloomStrength;
		}
		return mul_res_bloom;

//		return float4(mul_res, 1.0);
	}
}


float3 BloomCommon(sampler source, float4 pos, float2 texcoord, float2 dir)
{
	float3 color = tex2D(source, texcoord).rgb;

	float offset[3] = { 0.0, 1.3846153846, 3.2307692308 };
	float weight[3] = { 0.2270270270, 0.3162162162, 0.0702702703 };

	color *= weight[0];

	[loop]
	for(int i = 1; i < 3; ++i)
	{
		color += tex2D(source, texcoord + offset[i] * dir * BloomBlurOffset).rgb * weight[i];
		color += tex2D(source, texcoord - offset[i] * dir * BloomBlurOffset).rgb * weight[i];
	}

	return color;
}

float3 PrepareBlur(in float4 pos : SV_Position, in float2 texcoord : TEXCOORD) : COLOR
{
	float3 color = tex2D(ReShade::BackBuffer, texcoord).rgb;
	return pow(color, 1.0 / monitorgamma);
}

float3 BloomBlurHorizontal1(in float4 pos : SV_Position, in float2 texcoord : TEXCOORD) : COLOR
{
	if (!BLOOM)
	{
		discard;
	}
	return BloomCommon(BloomBlurSampler2, pos, texcoord, float2(ReShade::PixelSize.x, 0.0));
}

float3 BloomBlurHorizontal2(in float4 pos : SV_Position, in float2 texcoord : TEXCOORD) : COLOR
{
	if (!BLOOM)
	{
		discard;
	}
	return BloomCommon(BloomBlurSampler, pos, texcoord, 2 * float2(ReShade::PixelSize.x, 0.0));
}

float3 BloomBlurVertical1(in float4 pos : SV_Position, in float2 texcoord : TEXCOORD) : COLOR
{
	if (!BLOOM)
	{
		discard;
	}
	return BloomCommon(BloomBlurSampler2, pos, texcoord, float2(0.0, ReShade::PixelSize.y));
}

float3 BloomBlurVertical2(in float4 pos : SV_Position, in float2 texcoord : TEXCOORD) : COLOR
{
	if (!BLOOM)
	{
		discard;
	}
	return BloomCommon(BloomBlurSampler, pos, texcoord, float2(0.0, ReShade::PixelSize.y));
}


float4 PS_CRTGeomModFinal(float4 vpos : SV_Position, float2 uv : TexCoord) : SV_Target
{
	bool4 OUT_BOOLS = OUTS(uv);
	bool OUT_DISPLAY = OUT_BOOLS.x;
	bool OUT_DISPLAY_R = OUT_BOOLS.y;
	bool OUT_STARTS = OUT_BOOLS.z;
	bool OUT_STARTS_R = OUT_BOOLS.w;

	float2 bezel_uv = BezelUV(uv);
	float2 dim_uv = DimUV(uv);

	float4 screen_col = tex2D(ReShade::BackBuffer, uv);

	if (!CRT_EFFECT)	// CRT effect OFF
	{
		if (BLOOM)
		{
			float4 bloom = tex2D(BloomBlurSampler2, uv);
			screen_col += pow(bloom * monitorgamma * BloomContrast, BloomContrast) * BloomStrength;
		}
		if (USE_BEZEL)
		{
			float4 bezel_off = tex2D(bezel_sampler, bezel_uv);
			screen_col.rgb = lerp(screen_col.rgb, bezel_off.rgb, bezel_off.a);
		}
		return screen_col;

	}
	else	// CRT effect ON
	{

//		if (BLOOM)
//		{
//			float4 bloom = tex2D(BloomBlurSampler2, uv);
//			screen_col += pow(bloom * monitorgamma * BloomContrast, BloomContrast) * BloomStrength;
//		}

		if (OUT_DISPLAY || OUT_DISPLAY_R || OUT_STARTS || OUT_STARTS_R)
		{
			if (USE_BEZEL)
			{
				float4 bezel = tex2D(bezel_sampler, bezel_uv);
				screen_col.rgb = lerp(screen_col.rgb, bezel.rgb, bezel.a);
			}
			return screen_col;
		}

		if (USE_BEZEL)	// Display also the bezel over the display area
		{
			float4 bezel = tex2D(bezel_sampler, bezel_uv);
			screen_col.rgb = lerp(screen_col.rgb, bezel.rgb, bezel.a);
		}

		// Color the texel.
		return float4(screen_col.rgb, 1.0);
	}
}


technique GeomModCRT
<
	ui_label = "CRT效果+电视外观模拟-CRTGeomMOD";
	ui_tooltip = "功能完善的CRT，提供挡板图案遮罩，模拟电视外观";
>
{
	pass CRT_GeomMod
	{
		VertexShader = PostProcessVS;
		PixelShader = PS_CRTGeomMod;
	}
	pass PrepareForBlur
	{
		VertexShader = PostProcessVS;
		PixelShader = PrepareBlur;
		RenderTarget = BloomBlurTex2;
	}
	pass BlurHorizontal1
	{
		VertexShader = PostProcessVS;
		PixelShader = BloomBlurHorizontal1;
		RenderTarget = BloomBlurTex;
	}
	pass BlurHorizontal2
	{
		VertexShader = PostProcessVS;
		PixelShader = BloomBlurHorizontal2;
		RenderTarget = BloomBlurTex2;
	}
	pass BlurVertical1
	{
		VertexShader = PostProcessVS;
		PixelShader = BloomBlurVertical1;
		RenderTarget = BloomBlurTex;
	}
	pass BlurVertical2
	{
		VertexShader = PostProcessVS;
		PixelShader = BloomBlurVertical2;
		RenderTarget = BloomBlurTex2;
	}
	pass Finalize
	{
		VertexShader = PostProcessVS;
		PixelShader = PS_CRTGeomModFinal;
	}
}
