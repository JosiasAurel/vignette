//
//  ShaderUniforms.swift
//  vignette
//

import Foundation
import simd

/// Matches `Uniforms` in Shaders.metal — 16-byte aligned for float4 packing.
struct ShaderUniforms: Sendable {
    var time: Float = 0
    var intensity: Float = 0.35
    var speed: Float = 1
    var effectIndex: UInt32 = 0
    var resolution: SIMD2<Float> = .zero
    private var _pad0: SIMD2<Float> = .zero
}
