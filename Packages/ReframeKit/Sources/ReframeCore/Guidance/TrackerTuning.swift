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
    /// How tall someone has to be next to the tallest to belong, and to stop belonging. Whoever is smaller stands
    /// further back, like a stranger, unless they stand beside the others: children and people who sit.
    /// On the front camera one person is at arm's length, so friends behind look much smaller.
    public var joinShare = 0.6
    public var leaveShare = 0.4
    /// Somebody seen from behind has to be this tall next to a friend who shows their face.
    public var joinShareFromBehind = 0.75
    public var besideJoinShare = 0.35
    public var besideLeaveShare = 0.28
    /// Somebody small beside the others has their head this much lower, as a share of what they are shorter. Further
    /// back on the same ground, all heads are about as high as the phone.
    public var beside = 0.55...0.85
    /// Someone smaller who is cut off at the side of the picture is a passer-by, and nobody turns the phone for them.
    public var cutOffShare = 0.85
    /// Somebody cut off at the side who never showed a face is not with the others when they are this far away, and may
    /// be once they are closer than the first. In heights of a person: about half a metre.
    public var apart = 0.15...0.28
    /// This much of a body across has the head in it. Of anybody who shows less, nobody knows where they look.
    public var showsHead = 0.75
    /// Where a friend was lost from sight, they are still a friend after this long.
    public var friendMemory = 10.0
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
    /// Seconds after which something in the place of a person can be a thing.
    public var personMemory = 2.0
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
