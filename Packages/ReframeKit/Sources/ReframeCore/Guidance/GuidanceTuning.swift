extension GuidanceEngine {
    /// The numbers that a phone and real photos correct.
    public struct Tuning: Sendable {
        public var composer = Composer.Tuning()
        public var tracker = TrackerTuning()

        /// How close counts as right, in shares of the picture. Leaving takes a larger error than arriving.
        public var arrive = 0.035
        public var leave = 0.06
        /// A picture this close to right is good enough when nobody has been told to move yet. A guide that always
        /// finds something is soon ignored.
        public var goodEnough = 0.085
        /// A light that went on like this goes off a little later.
        public var noLongerGoodEnough = 0.11
        /// Where people stand well, be it the middle or a third. Most people like the middle best, so which one it is
        /// stays their choice. Once the light is on they may move a little more.
        public var betweenTheThirds = 0.3...0.7
        public var stillBetweenTheThirds = 0.27...0.73
        /// How far from our own choice they may then be, across, or up in a portrait.
        public var fineAcross = 0.2
        /// What is above the heads in a selfie is often why it is taken.
        public var fineAboveSelfies = 0.17
        /// A move that has started goes on until its error is this small, so the next one starts clean.
        public var finish = 0.018
        /// While walking, only an aim that is off by this much is worth interrupting for.
        public var interruptWalk = 0.12
        /// How much a size error weighs next to a position error.
        public var sizeWeight = 0.3
        /// While the light is on, it takes this much more to believe that legs are cut off.
        public var trustInTheLight = 1.08
        /// Seconds the framing has to hold before the shutter lights up.
        public var settle = 0.3
        /// Seconds the shutter stays lit while the subject is not found, which covers a blink.
        public var blink = 0.35
        /// A frame this small is too far to walk, so the zoom does it. Below the first it says zoom,
        /// above the second it says walk again.
        public var zoomInstead = 0.6...0.75
        /// Zoomed in this far or more, there is view to win by zooming out, and nobody has to walk backwards for it.
        /// Below the first it says step back again.
        public var zoomOutInstead = 1.05...1.2
        /// Finish one move before starting the next, unless another error is this many times larger.
        public var loyalty = 1.8
        /// Below the first the words turn gentle, above the second they turn back.
        public var smallMove = 0.3...0.45
        /// The error at which an arrow has its full length.
        public var longMove = 0.35
        /// The share of a background with edges in it that is called busy, and the share where it is calm again.
        public var busyBackdrop = 0.2...0.28

        /// A jump lifts head and feet by at least this much, and is over after this many seconds.
        public var jumpHeight = 0.02
        public var jumpTime = 0.9
        /// A row of at least this many people, this wide and this low, fits better in a picture held sideways.
        public var rowOfPeople = 3
        public var rowWidth = 0.85
        public var rowHeight = 0.58
        /// Seconds that turning the phone is suggested. Whoever keeps it upright has a reason to.
        public var turnOffer = 4.0
        /// How much a row that got the suggestion may differ from those limits before it goes away.
        public var rowSlack = 0.05
        /// Seconds with nobody in view after which a new row gets the suggestion again.
        public var newScene = 5.0
        /// A place this alike on both sides is symmetrical, and stops being it below the first.
        public var symmetry = 0.65...0.85
        /// How close to the mirror line somebody stands on it, and where they have left it.
        public var axisReach = 0.07...0.11
        /// Seconds that people who are cut off hold back the light. After that there is no more room to be had, or
        /// they are strangers. An arm is at its longest sooner.
        public var roomPatience = 8.0
        public var frontRoomPatience = 4.0
        /// Seconds without anybody cut off after which the next time counts from the start.
        public var roomMemory = 4.0

        public init() {}
    }
}
