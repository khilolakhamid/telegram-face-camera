import Foundation

/// Фильтр «One Euro» (Casiez et al., 2012): сильно гасит дрожание, когда лицо стоит,
/// и почти не добавляет задержки, когда лицо быстро движется.
public struct OneEuroFilter: Sendable {
    public var minCutoff: Double
    public var beta: Double
    public var derivativeCutoff: Double

    private var value: Double?
    private var derivative: Double = 0
    private var lastTime: TimeInterval?

    public init(minCutoff: Double, beta: Double, derivativeCutoff: Double = 1.0) {
        self.minCutoff = minCutoff
        self.beta = beta
        self.derivativeCutoff = derivativeCutoff
    }

    public mutating func reset() {
        value = nil
        derivative = 0
        lastTime = nil
    }

    public mutating func filter(_ x: Double, at time: TimeInterval) -> Double {
        guard let previous = value, let last = lastTime, time > last else {
            value = x
            derivative = 0
            lastTime = time
            return x
        }
        let dt = time - last
        let rawDerivative = (x - previous) / dt
        derivative += Self.alpha(cutoff: derivativeCutoff, dt: dt) * (rawDerivative - derivative)
        let cutoff = minCutoff + beta * abs(derivative)
        let filtered = previous + Self.alpha(cutoff: cutoff, dt: dt) * (x - previous)
        value = filtered
        lastTime = time
        return filtered
    }

    private static func alpha(cutoff: Double, dt: Double) -> Double {
        let tau = 1.0 / (2.0 * Double.pi * cutoff)
        return 1.0 / (1.0 + tau / dt)
    }
}
