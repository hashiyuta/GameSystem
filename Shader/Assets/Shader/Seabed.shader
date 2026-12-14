Shader "Custom/Seabed"
{
    Properties
    {
        _SandColor("Sand Color(砂の色)", Color) = (0.76, 0.68, 0.48, 1)
        _SandDarkColor("Sand Dark Color(砂の濃い色)", Color) = (0.52, 0.45, 0.30, 1)
        _RockColor("Rock Color(斜面の岩の色)", Color) = (0.25, 0.27, 0.24, 1)
        _NoiseScale("Noise Scale(まだら模様の細かさ)", Float) = 0.35
        _RippleScale("Ripple Scale(砂紋の細かさ)", Float) = 5.0
        _RippleStrength("Ripple Strength(砂紋の濃さ)", Range(0,1)) = 0.25
        _CausticColor("Caustic Color(光の網の色)", Color) = (0.6, 0.9, 1.0, 1)
        _CausticScale("Caustic Scale(光の網の細かさ)", Float) = 0.8
        _CausticSpeed("Caustic Speed(光の網の速さ)", Float) = 0.4
        _CausticStrength("Caustic Strength(光の網の強さ)", Range(0,2)) = 0.6
        _WaterHeight("Water Height(水面の高さ)", Float) = 0.0
    }

    SubShader
    {
        Tags
        {
            "RenderType" = "Opaque"
            "Queue" = "Geometry"
            "RenderPipeline" = "UniversalPipeline"
        }

        HLSLINCLUDE
        #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Core.hlsl"

        CBUFFER_START(UnityPerMaterial)
            half4 _SandColor;
            half4 _SandDarkColor;
            half4 _RockColor;
            half4 _CausticColor;
            float _NoiseScale;
            float _RippleScale;
            half _RippleStrength;
            float _CausticScale;
            float _CausticSpeed;
            half _CausticStrength;
            float _WaterHeight;
        CBUFFER_END

        struct Attributes
        {
            float4 positionOS : POSITION;
            float3 normalOS   : NORMAL;
        };

        struct Varyings
        {
            float4 positionCS : SV_POSITION;
            float3 positionWS : TEXCOORD0;
            float3 normalWS   : TEXCOORD1;
        };

        Varyings vert(Attributes input)
        {
            Varyings output;
            output.positionWS = TransformObjectToWorld(input.positionOS.xyz);
            output.positionCS = TransformWorldToHClip(output.positionWS);
            output.normalWS = TransformObjectToWorldNormal(input.normalOS);
            return output;
        }
        ENDHLSL

        Pass
        {
            Name "ForwardLit"
            Tags { "LightMode" = "UniversalForward" }

            HLSLPROGRAM
            #pragma vertex vert
            #pragma fragment frag

            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Lighting.hlsl"

            float Hash(float2 p)
            {
                p = frac(p * float2(123.34, 456.21));
                p += dot(p, p + 45.32);
                return frac(p.x * p.y);
            }

            // なめらかなノイズ
            float Noise(float2 p)
            {
                float2 i = floor(p);
                float2 f = frac(p);
                f = f * f * (3.0 - 2.0 * f);

                float a = Hash(i);
                float b = Hash(i + float2(1, 0));
                float c = Hash(i + float2(0, 1));
                float d = Hash(i + float2(1, 1));

                return lerp(lerp(a, b, f.x), lerp(c, d, f.x), f.y);
            }

            // 水中でゆらめく光の網模様
            float Caustics(float2 p, float t)
            {
                float n1 = Noise(p + float2(t, t * 0.7));
                float n2 = Noise(p * 1.3 - float2(t * 0.8, t));
                return pow(saturate(1.0 - abs(n1 - n2)), 10.0);
            }

            half4 frag(Varyings input) : SV_Target
            {
                float2 pos = input.positionWS.xz;
                float3 normalWS = normalize(input.normalWS);

                // 砂のまだら模様
                float n = Noise(pos * _NoiseScale) * 0.7 + Noise(pos * _NoiseScale * 4.0) * 0.3;
                half3 albedo = lerp(_SandDarkColor.rgb, _SandColor.rgb, n);

                // ノイズで曲げた縞模様
                float warp = Noise(pos * 0.6) * 6.0;
                float ripple = sin((pos.x + pos.y * 0.3) * _RippleScale + warp);
                albedo *= 1.0 + ripple * _RippleStrength * 0.5;

                // 細かい砂粒
                albedo *= 0.9 + 0.2 * Noise(pos * 25.0);

                // 急斜面は岩にする
                float rockFactor = smoothstep(0.1, 0.35, 1.0 - normalWS.y);
                half3 rock = _RockColor.rgb * (0.6 + 0.8 * Noise(pos * 2.0 + input.positionWS.y * 2.0));
                albedo = lerp(albedo, rock, rockFactor);

                // ライティング
                Light mainLight = GetMainLight();
                half NdotL = saturate(dot(normalWS, mainLight.direction));
                half3 lighting = SampleSH(normalWS) + mainLight.color * NdotL;
                half3 color = albedo * lighting;

                // コースティクス
                float underwater = saturate((_WaterHeight - input.positionWS.y) * 2.0);
                float caustic = Caustics(pos * _CausticScale, _Time.y * _CausticSpeed);
                color += _CausticColor.rgb * mainLight.color * caustic * _CausticStrength * NdotL * underwater;

                return half4(color, 1);
            }
            ENDHLSL
        }

        Pass
        {
            Name "DepthOnly"
            Tags { "LightMode" = "DepthOnly" }
            ZWrite On
            ColorMask R

            HLSLPROGRAM
            #pragma vertex vert
            #pragma fragment fragDepth

            half fragDepth(Varyings input) : SV_Target
            {
                return input.positionCS.z;
            }
            ENDHLSL
        }

        Pass
        {
            Name "DepthNormals"
            Tags { "LightMode" = "DepthNormals" }
            ZWrite On

            HLSLPROGRAM
            #pragma vertex vert
            #pragma fragment fragNormals

            half4 fragNormals(Varyings input) : SV_Target
            {
                return half4(normalize(input.normalWS), 0);
            }
            ENDHLSL
        }
    }
}
