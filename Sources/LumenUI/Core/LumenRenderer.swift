import Foundation
import Metal

public enum LumenError: Error {
    case functionNotFound(String)
}

/// Process-wide Metal state shared by every Lumen view:
/// device, command queue, shader libraries and a pipeline cache.
public final class LumenRenderer: @unchecked Sendable {
    public static let shared = LumenRenderer()

    public let device: MTLDevice
    public let commandQueue: MTLCommandQueue

    private struct PipelineKey: Hashable {
        let fragment: String
        let format: MTLPixelFormat
    }

    private var libraries: [MTLLibrary] = []
    private var pipelines: [PipelineKey: MTLRenderPipelineState] = [:]
    private var failedKeys: Set<PipelineKey> = []
    private let lock = NSLock()

    private init() {
        guard let device = MTLCreateSystemDefaultDevice(),
              let queue = device.makeCommandQueue() else {
            fatalError("LumenUI: Metal is not available on this device.")
        }
        self.device = device
        self.commandQueue = queue

        do {
            libraries.append(try device.makeDefaultLibrary(bundle: .module))
        } catch {
            print("LumenUI: could not load the package shader library: \(error)")
        }
    }

    /// Adds a library searched before the built-in one (custom styles).
    public func register(library: MTLLibrary) {
        lock.lock()
        libraries.insert(library, at: 0)
        pipelines.removeAll()
        computePipelines.removeAll()
        failedKeys.removeAll()
        lock.unlock()
        // The glyph cache takes its own lock and later asks the renderer for
        // functions, so it is never invalidated while holding this one.
        LumenGlyphCache.shared.invalidate()
    }

    /// Compiles Metal source at runtime and registers it.
    public func registerLibrary(source: String) throws {
        let library = try device.makeLibrary(source: source, options: nil)
        register(library: library)
    }

    func pipeline(fragment: String, pixelFormat: MTLPixelFormat) throws -> MTLRenderPipelineState {
        lock.lock()
        defer { lock.unlock() }

        let key = PipelineKey(fragment: fragment, format: pixelFormat)
        if let cached = pipelines[key] {
            return cached
        }

        do {
            guard let vertexFunction = findFunction("lumen_fullscreen_vertex") else {
                throw LumenError.functionNotFound("lumen_fullscreen_vertex")
            }
            guard let fragmentFunction = findFunction(fragment) else {
                throw LumenError.functionNotFound(fragment)
            }

            let descriptor = MTLRenderPipelineDescriptor()
            descriptor.label = "Lumen.\(fragment)"
            descriptor.vertexFunction = vertexFunction
            descriptor.fragmentFunction = fragmentFunction
            descriptor.colorAttachments[0].pixelFormat = pixelFormat

            let state = try device.makeRenderPipelineState(descriptor: descriptor)
            pipelines[key] = state
            return state
        } catch {
            if failedKeys.insert(key).inserted {
                print("LumenUI: pipeline '\(fragment)' failed: \(error)")
            }
            throw error
        }
    }

    private var computePipelines: [String: MTLComputePipelineState] = [:]

    /// A compute pipeline for a kernel in the registered libraries, cached.
    func computePipeline(_ kernel: String) throws -> MTLComputePipelineState {
        lock.lock()
        defer { lock.unlock() }
        if let cached = computePipelines[kernel] { return cached }
        guard let function = findFunction(kernel) else { throw LumenError.functionNotFound(kernel) }
        let state = try device.makeComputePipelineState(function: function)
        computePipelines[kernel] = state
        return state
    }

    /// Names of every function in the registered libraries.
    var functionNames: [String] {
        lock.lock()
        defer { lock.unlock() }
        return libraries.flatMap(\.functionNames)
    }

    func function(named name: String) -> MTLFunction? {
        lock.lock()
        defer { lock.unlock() }
        return findFunction(name)
    }

    /// Looks a function up in the registered libraries. Callers must hold `lock`.
    private func findFunction(_ name: String) -> MTLFunction? {
        for library in libraries {
            if let function = library.makeFunction(name: name) {
                return function
            }
        }
        return nil
    }
}
