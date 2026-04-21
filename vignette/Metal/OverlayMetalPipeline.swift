//
//  OverlayMetalPipeline.swift
//  vignette
//
//  Builds the render pipeline once per `MTLDevice` under a lock so multiple displays don’t race
// Metal’s on-disk shader cache (`functions.list` flock).
//

import Foundation
import Metal

enum OverlayMetalPipelineError: Error {
    case missingLibraryOrFunctions
    case buildFailed(Error)
}

enum OverlayMetalPipeline {
    private static let lock = NSLock()
    private static var pipelines: [ObjectIdentifier: MTLRenderPipelineState] = [:]

    /// Thread-safe; safe to call from `@MainActor` when creating multiple overlay `MTKView`s.
    static func renderPipelineState(device: MTLDevice, pixelFormat: MTLPixelFormat = .bgra8Unorm) throws -> MTLRenderPipelineState {
        lock.lock()
        defer { lock.unlock() }

        let key = ObjectIdentifier(device)
        if let cached = pipelines[key] {
            return cached
        }

        guard let library = device.makeDefaultLibrary(),
              let vertexFunction = library.makeFunction(name: "vignette_vertex"),
              let fragmentFunction = library.makeFunction(name: "vignette_fragment")
        else {
            throw OverlayMetalPipelineError.missingLibraryOrFunctions
        }

        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = vertexFunction
        descriptor.fragmentFunction = fragmentFunction
        descriptor.colorAttachments[0].pixelFormat = pixelFormat
        let attachment = descriptor.colorAttachments[0]!
        attachment.isBlendingEnabled = true
        /// Fragment output is premultiplied (`float4(color * alpha, alpha)`), so RGB must use
        /// `.one` here. Using `.sourceAlpha` would multiply alpha a second time and make subtle
        /// overlays like film grain nearly invisible (`color * alpha^2`).
        attachment.sourceRGBBlendFactor = .one
        attachment.destinationRGBBlendFactor = .oneMinusSourceAlpha
        attachment.sourceAlphaBlendFactor = .one
        attachment.destinationAlphaBlendFactor = .oneMinusSourceAlpha
        attachment.rgbBlendOperation = .add
        attachment.alphaBlendOperation = .add

        do {
            let state = try device.makeRenderPipelineState(descriptor: descriptor)
            pipelines[key] = state
            return state
        } catch {
            throw OverlayMetalPipelineError.buildFailed(error)
        }
    }
}
