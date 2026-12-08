High-level shader language

Shader "Custom/SimpleWater"
{
    Properties
    {
        _ShallowColor("Shallow Color(浅瀬の色)", Color) = (0.3,0.8,0.9,1)
        _DeepColor("Deep Color(深場の色)",Color) = (0.05,0.2,0.5,1)
        DepthDistance("Depth Distance(透ける深さ)"), Float) = 2.0
        _Smoothness("Smoothness(ツヤ)", Range(0,1)) = 0.9
    }

    SubShader
    {
        Tags
            { 
                "RenderType" = "Transparent"
                "Queue" = "Transparent"
                "RenderPipeline" = "UniversalPipeline"
            }

            Blend SrcAlpha OneMinusSrcAlpha
            ZWrite Off

        Pass
        {
            Name "ForwardLit"
            Tags {"LightMode" = "UniversalForward"}

            HLSLPROGRAM

            #pragma vertex vert
            #pragma fragment frag

           #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Core.hlsl"
            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/DeclareDepthTexture.hlsl"
            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Lighting.hlsl"

            struct Attributes
            {
                float4 positionOS : POSITION;
                float3 normalOS   : NORMAL;
            };

            struct Varyings
            {
                float4 positionCS : SV_POSITION;
                float4 screenPos  ; TEXCOORD0;
                float3 positionWS : TEXCOORD1;
                float3 normalWS   : TEXCOORD2;
            };

            CBUFFER_START(UnityPerMaterial)
                half4 _ShallowColor;
                half4 _DeepColor;
                float _DepthDistance;
                half _ Smoothness;
            CBUFFER_END

            // 頂点シェーダー
            Varyings vert(Attributes input)
            {
                Varyings output;

                // オブジェクト座標をワールド座標・クリップ座標に変換
                VertexPositionInputs vertexInput = GetVertexPositionInputs(input.positionOS.xyz);
                output.positionCS = vertexInput.positionCS;
                output.positionWS = vertexInput.positionWS;

                // 法線をワールド座標に変換
                output.normalWS = TransformObjectToWorldNormal(input.normalOS);

                // Screen Position (Mode:Raw) に相当する値を計算してフラグメントへ渡す
                output.screenPos = ComputeScreenPos(output.positionCS);

                return output;
            }

            // フラグメントシェーダー
            half4 frag(Varyings input) : SV_Target
            {
                // 1. 浅瀬の透け感の計算----------------------------------------
                
                // 画面上のUV座標の計算
                float2 screenUV = input.screenPos.xy / input.screenPos.w;

                // カメラから水面の下までの生の深度を取得
                float rawDepth = SampleSceneDepth(screenUV);
                // カメラからの実際の距離に変換
                float sceneEyeDepth = LinearEyeDepth(rawDEpth, _ZBufferParams);

                // Screen Position (Raw) の A (w成分) に相当
                float waterEyeDepth = input.screenPos.w;

                // 水面の真下にある地面までの距離
                float depthDiff = sceneEyeDepth - waterEyeDepth;

                // 深さの差を0.0～1.0に正規化
                float depthFactor = saturate(depthDiff / _DepthDistance);

                // 2. 色と透明度の決定------------------------------------------

                // 浅瀬の色と深場の色をブレンド
                half3 = waterColor = lerp(_ShallowColor.rgb, _DeepColor.rgb, depthFactor);

                // 簡易的な太陽光のハイライト
                Light mainLight = GetMainLight();
                float3 viewDir = normalize(_WorldSpaceCameraPos - input.positionWS);
                float3 halfVector = normalize(mainLight.direction + viewDir);
                float NdotH = saturate(dot(normalize(input.normalWS), halfVector));
                float specular = pow(NdotH, _Smoothness * 128.0) * _Smoothness;

                half3 finalColor = waterColor + (mainLight.color * specular);

                // Alpha : depthFactor をそのまま透明度として出力
                return half4(finalColor, depthFactor);
            }
            ENDHLSL
        }
    }
}
