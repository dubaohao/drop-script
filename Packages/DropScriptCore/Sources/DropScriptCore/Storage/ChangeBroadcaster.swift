import Foundation

/// 变更广播器：为每个订阅者创建独立的事件流，并支持一次广播给所有订阅者。
/// 用锁保护订阅表，因此标记为 @unchecked Sendable。
final class ChangeBroadcaster: @unchecked Sendable {
    private let lock = NSLock()
    private var continuations: [UUID: AsyncStream<StoreEvent>.Continuation] = [:]

    /// 创建一个新的订阅流；订阅者结束后自动从表中移除
    func makeStream() -> AsyncStream<StoreEvent> {
        AsyncStream { continuation in
            let token = UUID()
            lock.lock()
            continuations[token] = continuation
            lock.unlock()

            continuation.onTermination = { [weak self] _ in
                guard let self else { return }
                self.lock.lock()
                self.continuations[token] = nil
                self.lock.unlock()
            }
        }
    }

    /// 向所有订阅者广播事件
    func send(_ event: StoreEvent) {
        lock.lock()
        let targets = Array(continuations.values)
        lock.unlock()

        for continuation in targets {
            continuation.yield(event)
        }
    }
}
