import Foundation

/// Erzeugt Links, die ein Video an einer bestimmten Stelle öffnen.
enum VideoLinks {
    static func timestampURL(base: String?, seconds: Int) -> URL? {
        guard let base, seconds >= 0,
              let comps = URLComponents(string: base.trimmingCharacters(in: .whitespacesAndNewlines)),
              let host = comps.host?.lowercased() else { return nil }

        if let id = youTubeID(comps: comps, host: host) {
            return URL(string: "https://www.youtube.com/watch?v=\(id)&t=\(seconds)s")
        }
        if host.hasSuffix("vimeo.com") {
            var c = comps
            c.fragment = "t=\(seconds)s"
            return c.url
        }
        if host.hasSuffix("dailymotion.com") {
            var c = comps
            var items = (c.queryItems ?? []).filter { $0.name != "start" }
            items.append(URLQueryItem(name: "start", value: String(seconds)))
            c.queryItems = items
            return c.url
        }
        return nil
    }

    static func youTubeID(comps: URLComponents, host: String) -> String? {
        let parts = comps.path.split(separator: "/").map(String.init)
        if host == "youtu.be" || host.hasSuffix(".youtu.be") {
            return parts.first
        }
        guard host.hasSuffix("youtube.com") || host.hasSuffix("youtube-nocookie.com") else { return nil }
        if let v = comps.queryItems?.first(where: { $0.name == "v" })?.value, !v.isEmpty {
            return v
        }
        if parts.count >= 2, ["shorts", "live", "embed", "v"].contains(parts[0]) {
            return parts[1]
        }
        return nil
    }

    static func isLikelyVideoURL(_ text: String) -> Bool {
        guard let url = URL(string: text.trimmingCharacters(in: .whitespacesAndNewlines)),
              let scheme = url.scheme?.lowercased() else { return false }
        return (scheme == "http" || scheme == "https") && url.host != nil
    }

    static func searchURL(for query: String) -> URL? {
        var comps = URLComponents(string: "https://duckduckgo.com/")
        comps?.queryItems = [URLQueryItem(name: "q", value: query)]
        return comps?.url
    }
}
