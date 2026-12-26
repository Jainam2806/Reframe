import Foundation

/// How long things are remembered, and who belongs in the picture.
public struct TrackerTuning: Sendable {
    /// Seconds a person, a face or a thing stays when it is not found.
    public var patience = 0.6
    /// Seconds a person of the group is waited for while somebody else is in front of them.
    public var longPatience = 2.5
    /// How far someone can seem to jump between two frames, and how alike in height they then have to be.
    public var leap = 0.25
    public var sameHeight = 0.75...1.33
    public var verySameHeight = 0.87...1.15
    public var coveringShare = 0.8
    /// Seconds someone new has to stay before they join the group, or take over from a thing.
    public var joinDelay = 1.5
    /// Faster sideways than this, in picture widths a second, is walking by.
    public var strollingSpeed = 0.12
    /// How tall someone has to be next to the tallest to belong, and to stop belonging.
    /// On the front camera one person is at arm's length, so friends behind look much smaller.
    public var joinShare = 0.5
    public var leaveShare = 0.38
    public var frontJoinShare = 0.3
    public var frontLeaveShare = 0.22
    /// How far a face can move between two frames, in face widths.
    public var faceReach = 1.2
    /// Seconds a different thing has to stand out before the advice changes to it.
    public var switchDelay = 0.4
    public var sameThing = 0.25
    /// A thing that covers a person this well is that person.
    public var samePerson = 0.4
    public var objectConfidence = 0.5
    /// One or two tiny people have to be alone for this long. More of them are a crowd and not a friend in a view.
    public var crowdMemory = 3.0
    /// Something that fills the picture is a background. Something tiny is a detail.
    public var objectArea = 0.008...0.8
    /// Something this wide fills the picture from side to side, like a range of mountains or a plate. It has no better
    /// place to go to. Below the first it gets guidance, and it loses it above the second.
    public var objectWidth = 0.72...0.8

    /// The size of what is followed after a tap on something that no detector knows.
    public var tapSize = 0.2

    public init() {}
}

/// Tells the camera to follow something by its looks, or to stop doing that.
public enum TrackingOrder: Equatable, Sendable {
    case start(FrameRect)
    case stop
}
