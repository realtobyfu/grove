import Foundation

/// Picks one small group of pieces that are all close to each other.
enum NearbyGroup {
    /// The closest group of at least three, or nothing. Every piece must be
    /// close to every other one, so a chain of loosely linked pieces does not
    /// count. A group the user turned down stays away, and so does one that
    /// shares more than half of its pieces with it.
    ///
    /// `sources` names the newsletter a piece came from. A group takes one
    /// issue of each at most: they are close because one person wrote them.
    static func pick(
        from ids: [UUID],
        limit: Int = 4,
        minScore: Double,
        dismissed: [Set<UUID>] = [],
        sources: [UUID: String] = [:],
        score: (UUID, UUID) -> Double
    ) -> [UUID] {
        guard ids.count >= 3, limit >= 3 else { return [] }

        var scores = Array(repeating: Array(repeating: 0.0, count: ids.count), count: ids.count)
        for a in ids.indices {
            for b in ids.indices where b > a {
                if let source = sources[ids[a]], source == sources[ids[b]] { continue }
                let value = score(ids[a], ids[b])
                scores[a][b] = value
                scores[b][a] = value
            }
        }

        var best: (members: [Int], closeness: Double)?
        for seed in ids.indices {
            var members = [seed]
            let candidates = ids.indices
                .filter { $0 != seed && scores[seed][$0] >= minScore }
                .sorted { scores[seed][$0] > scores[seed][$1] }
            for candidate in candidates where members.count < limit {
                if members.allSatisfy({ scores[$0][candidate] >= minScore }) { members.append(candidate) }
            }
            guard members.count >= 3 else { continue }

            let group = Set(members.map { ids[$0] })
            if dismissed.contains(where: { $0.intersection(group).count * 2 > group.count }) { continue }

            var total = 0.0, pairs = 0.0
            for a in members {
                for b in members where b > a {
                    total += scores[a][b]
                    pairs += 1
                }
            }
            let closeness = total / pairs
            if closeness > (best?.closeness ?? 0) { best = (members, closeness) }
        }
        return best?.members.map { ids[$0] } ?? []
    }
}
