//
//  OverlayRenderer.swift
//  vignette
//

import AppKit
import Foundation
import Metal
import MetalKit
import QuartzCore
import simd

/// Thread-safe uniform snapshot for cross-thread `draw(in:)` access from `MTKView`.
final class UniformBufferState: @unchecked Sendable {
    private let lock = NSLock()
    private var storage = ShaderUniforms()

    func update(_ mutation: (inout ShaderUniforms) -> Void) {
        lock.lock()
        mutation(&storage)
        lock.unlock()
    }

    func read() -> ShaderUniforms {
        lock.lock()
        let v = storage
        lock.unlock()
        return v
    }
}

final class OverlayRenderer: NSObject, MTKViewDelegate {
    private let device: MTLDevice
    private let commandQueue: MTLCommandQueue
    private let pipelineState: MTLRenderPipelineState
    private var uniformBuffer: MTLBuffer?
    private let uniforms = UniformBufferState()

    init(device: MTLDevice, mtkView: MTKView, pipelineState: MTLRenderPipelineState) {
        self.device = device
        self.pipelineState = pipelineState
        guard let queue = device.makeCommandQueue() else {
            fatalError("Failed to create Metal command queue")
        }
        self.commandQueue = queue
        super.init()
        mtkView.device = device
        mtkView.delegate = self
        mtkView.framebufferOnly = true
        mtkView.colorPixelFormat = .bgra8Unorm
        mtkView.layer?.isOpaque = false
        mtkView.wantsLayer = true
        mtkView.clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        mtkView.preferredFramesPerSecond = 60
        mtkView.isPaused = false
        mtkView.enableSetNeedsDisplay = false

        /// Constant buffer offsets are conventionally padded to 256 bytes on macOS.
        uniformBuffer = device.makeBuffer(
            length: 256,
            options: .storageModeShared
        )
    }

    func apply(uniforms u: ShaderUniforms) {
        uniforms.update { storage in
            storage = u
        }
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {
        uniforms.update {
            $0.resolution = SIMD2(Float(size.width), Float(size.height))
        }
    }

    func draw(in view: MTKView) {
        guard let drawable = view.currentDrawable,
              let descriptor = view.currentRenderPassDescriptor,
              let commandBuffer = commandQueue.makeCommandBuffer(),
              let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: descriptor),
              let ub = uniformBuffer
        else { return }

        var local = uniforms.read()
        local.time = Float(CACurrentMediaTime())
        if local.resolution.x <= 0 || local.resolution.y <= 0 {
            local.resolution = SIMD2(Float(view.drawableSize.width), Float(view.drawableSize.height))
        }
        let ptr = ub.contents().bindMemory(to: ShaderUniforms.self, capacity: 1)
        ptr.pointee = local

        encoder.setRenderPipelineState(pipelineState)
        encoder.setFragmentBuffer(ub, offset: 0, index: 0)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()
        commandBuffer.present(drawable)
        commandBuffer.commit()
    }
}
