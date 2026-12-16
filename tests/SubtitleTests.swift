import Foundation
import Testing
@testable import ClipShadows

@Suite(.hangGuard)
struct SubtitleTests {
    @Test func importsUTF8BOMMultilineAndUnorderedCues() throws {
        let input = "\u{feff}1\r\n00:01:00,250 --> 00:01:01,880\r\n最後の行\r\n\r\n2\r\n00:00:00,000 --> 00:00:03,005\r\nOlá!\r\nTwo lines\r\n"
        let cues = try SubtitleFile.parse(input)
        #expect(cues.map(\.text) == ["Olá!\nTwo lines", "最後の行"])
        #expect(cues.last?.startTime == 60.25)
        for format in SubtitleFile.Format.allCases {
            let text = try SubtitleFile.serialize(cues, as: format)
            let decoded = try SubtitleFile.parse(text)
            #expect(decoded.map(\.text) == cues.map(\.text))
            #expect(decoded.map(\.endTime) == cues.map(\.endTime))
        }
    }

    @Test func webVTTNotesIdentifiersAndPositionSettings() throws {
        let source = """
        WEBVTT

        NOTE local annotations
        ignored

        cue-1
        00:04.045 --> 00:06.000 line:80% align:center
        Hello
        """
        let parsed = try SubtitleFile.parse(source)
        #expect(parsed.count == 1)
        #expect(parsed.first?.startTime == 4.045)
        #expect(parsed.first?.text == "Hello")
    }

    @Test func roundingCarriesAndBlankCuesAreReported() throws {
        let cue = CaptionCue(id: UUID(), text: "Roll over", startTime: 59.9999, endTime: 3599.9999)
        let srt = try SubtitleFile.serialize([cue], as: .srt)
        #expect(srt.contains("00:01:00,000 --> 01:00:00,000"))
        #expect(throws: EditorError.self) { try SubtitleFile.parse("1\n00:00:02,00 --> 00:00:01,000\nbad") }
        #expect(throws: EditorError.self) { try SubtitleFile.parse("1\n00:00:01,000 --> 00:00:01,000\nbad") }
        #expect(throws: EditorError.self) { try SubtitleFile.parse("1\n00:00:01,000 --> 00:00:04,000\nok\n\nbad") }
        #expect(throws: EditorError.self) { try SubtitleFile.parse("WEBVTT\n\n") }
        #expect(throws: EditorError.self) {
            try SubtitleFile.serialize([CaptionCue(id: UUID(), text: " ", startTime: 0, endTime: 1)], as: .srt)
        }
    }

    @Test func retimedSpeechFitsAtTheCorrectOffset() throws {
        var clip = Fixture.project().clips[1]
        clip.speed = 2
        let words = [SpokenWord(text: "one", start: 0.4, duration: 0.4),
                     SpokenWord(text: "two", start: 1.0, duration: 0.2),
                     SpokenWord(text: "three", start: 4.8, duration: 0.6)]
        let cues = SmartAutoTools.group(words, for: clip, style: .cleanBox, wordsPerCue: 2)
        try #require(cues.count == 2)
        #expect(cues[0].text == "one two")
        #expect(cues[0].startTime == 5.2)
        #expect(cues[0].endTime == 5.6)
        #expect(cues[1].endTime == clip.timelineEnd)
        #expect(cues[0].linkedClipID == clip.id)
    }

    @Test func generatedCaptionsFollowEditsWhileManualCuesStayFixed() throws {
        var project = Fixture.project()
        var clip = project.clips[0]
        var cue = CaptionCue(id: UUID(), text: "linked", startTime: 1, endTime: 4)
        cue.linkedClipID = clip.id
        let manual = CaptionCue(id: UUID(), text: "fixed", startTime: 0, endTime: 1)
        project.captions = [manual, cue]
        clip.speed = 2
        project.updateClip(clip)
        #expect(project.captions.last?.startTime == 0.5)
        #expect(project.captions.last?.endTime == 2)
        let right = project.split(clip.id, at: 1)
        #expect(project.captions.count == 3)
        #expect(project.captions.last?.linkedClipID == right)
        #expect(project.captions.last?.startTime == 1)
        project.removeClip(clip.id, ripple: true)
        #expect(project.captions.count == 2)
        #expect(project.captions.first == manual)
        #expect(project.captions.last?.startTime == 0)
    }
}
