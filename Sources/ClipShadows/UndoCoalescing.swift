import Foundation

/// Merge consecutive changes only if the same continuous control changed.
/// Multi-field actions (look presets, resets, toggles) remain separate undo steps.
private func sliderKey<Value: Equatable>(_ old: Value, _ new: Value, _ group: String,
                                         _ paths: [WritableKeyPath<Value, Double>]) -> String? {
    for (index, path) in paths.enumerated() where old[keyPath: path] != new[keyPath: path] {
        var copy = old
        copy[keyPath: path] = new[keyPath: path]
        return copy == new ? "\(group)-\(index)" : nil
    }
    return nil
}

extension ColorGrade {
    func sliderKeyFrom(_ old: Self, group: String) -> String? {
        sliderKey(old, self, group, [\.exposure, \.contrast, \.saturation, \.temperature, \.tint,
                                     \.highlights, \.shadows, \.vibrance, \.sharpness, \.vignette])
    }
}

extension TimelineClip {
    func mergeKey(from old: Self) -> String? {
        if grade != old.grade {
            return grade.sliderKeyFrom(old.grade, group: "color-\(id)")
        }
        if let endTransform, let original = old.endTransform, endTransform != original {
            return sliderKey(original, endTransform, "end-\(id)",
                             [\.scale, \.panX, \.panY, \.rotationDegrees, \.opacity])
        }
        return sliderKey(old, self, "clip-\(id)", [\.speed, \.volume, \.fadeIn, \.fadeOut, \.transitionDuration,
                                                   \.transform.scale, \.transform.panX, \.transform.panY,
                                                   \.transform.rotationDegrees, \.transform.opacity])
    }
}

extension CaptionCue {
    func mergeKey(from old: Self) -> String? {
        if text != old.text { return "text-\(id)" }
        return sliderKey(old, self, "cue-\(id)", [\.fontSize, \.yPosition, \.startTime, \.endTime])
    }
}
