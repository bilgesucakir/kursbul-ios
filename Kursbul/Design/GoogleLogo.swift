import SwiftUI

/// Google's "G" for the Google sign-in button only. The outline and colours come from Google's official sign-in
/// branding pack (developers.google.com/identity/branding-guidelines, signin-assets.zip), the same as the Android
/// app's `ic_google_g.xml`: one path in a 20 x 20 box filled with an angular gradient around (9.6819, 9.7927).
struct GoogleLogo: View {
    var body: some View {
        GoogleGShape()
            .fill(AngularGradient(stops: Self.stops, center: UnitPoint(x: 0.48409, y: 0.48963)))
            .aspectRatio(1, contentMode: .fit)
            .accessibilityHidden(true)
    }

    private static let stops: [Gradient.Stop] = [
            .init(color: Color(red: 0.192, green: 0.525, blue: 1.000), location: 0),
            .init(color: Color(red: 0.192, green: 0.525, blue: 1.000), location: 0.075),
            .init(color: Color(red: 0.000, green: 0.647, blue: 0.718), location: 0.1436),
            .init(color: Color(red: 0.055, green: 0.737, blue: 0.373), location: 0.2108),
            .init(color: Color(red: 0.055, green: 0.737, blue: 0.373), location: 0.3047),
            .init(color: Color(red: 0.424, green: 0.769, blue: 0.000), location: 0.3725),
            .init(color: Color(red: 1.000, green: 0.800, blue: 0.000), location: 0.4406),
            .init(color: Color(red: 1.000, green: 0.827, blue: 0.078), location: 0.5053),
            .init(color: Color(red: 1.000, green: 0.800, blue: 0.000), location: 0.5742),
            .init(color: Color(red: 1.000, green: 0.416, blue: 0.169), location: 0.6336),
            .init(color: Color(red: 0.992, green: 0.275, blue: 0.255), location: 0.6786),
            .init(color: Color(red: 1.000, green: 0.275, blue: 0.255), location: 0.875),
            .init(color: Color(red: 1.000, green: 0.275, blue: 0.255), location: 0.8864),
            .init(color: Color(red: 0.192, green: 0.525, blue: 1.000), location: 0.9839),
            .init(color: Color(red: 0.192, green: 0.525, blue: 1.000), location: 1)
    ]
}

private struct GoogleGShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: 19.3987, y: 8.1814))
        p.addLine(to: CGPoint(x: 9.9849, y: 8.1814))
        p.addLine(to: CGPoint(x: 9.9849, y: 12.0445))
        p.addLine(to: CGPoint(x: 15.3598, y: 12.0445))
        p.addCurve(to: CGPoint(x: 13.3676, y: 15.0712), control1: CGPoint(x: 15.1286, y: 13.2940), control2: CGPoint(x: 14.4294, y: 14.3596))
        p.addCurve(to: CGPoint(x: 9.9849, y: 16.0211), control1: CGPoint(x: 12.4746, y: 15.6716), control2: CGPoint(x: 11.3266, y: 16.0211))
        p.addCurve(to: CGPoint(x: 4.3947, y: 11.9004), control1: CGPoint(x: 7.3864, y: 16.0211), control2: CGPoint(x: 5.1823, y: 14.2666))
        p.addCurve(to: CGPoint(x: 4.0853, y: 9.9983), control1: CGPoint(x: 4.1952, y: 11.2989), control2: CGPoint(x: 4.0853, y: 10.6599))
        p.addCurve(to: CGPoint(x: 4.3947, y: 8.0962), control1: CGPoint(x: 4.0853, y: 9.3367), control2: CGPoint(x: 4.1952, y: 8.6966))
        p.addCurve(to: CGPoint(x: 9.9849, y: 3.9755), control1: CGPoint(x: 5.1823, y: 5.7311), control2: CGPoint(x: 7.3864, y: 3.9755))
        p.addCurve(to: CGPoint(x: 13.8039, y: 5.4713), control1: CGPoint(x: 11.4524, y: 3.9755), control2: CGPoint(x: 12.7670, y: 4.4816))
        p.addLine(to: CGPoint(x: 16.6653, y: 2.6057))
        p.addCurve(to: CGPoint(x: 9.9849, y: 0.0000), control1: CGPoint(x: 14.9360, y: 0.9908), control2: CGPoint(x: 12.6786, y: 0.0000))
        p.addCurve(to: CGPoint(x: 1.0618, y: 5.5076), control1: CGPoint(x: 6.0832, y: 0.0000), control2: CGPoint(x: 2.7050, y: 2.2414))
        p.addCurve(to: CGPoint(x: 0.0000, y: 9.9994), control1: CGPoint(x: 0.3830, y: 6.8592), control2: CGPoint(x: 0.0000, y: 8.3834))
        p.addCurve(to: CGPoint(x: 1.0618, y: 14.4913), control1: CGPoint(x: 0.0000, y: 11.6155), control2: CGPoint(x: 0.3830, y: 13.1396))
        p.addCurve(to: CGPoint(x: 9.9849, y: 20.0000), control1: CGPoint(x: 2.7050, y: 17.7597), control2: CGPoint(x: 6.0832, y: 20.0000))
        p.addCurve(to: CGPoint(x: 16.6018, y: 17.5861), control1: CGPoint(x: 12.6797, y: 20.0000), control2: CGPoint(x: 14.9485, y: 19.1137))
        p.addCurve(to: CGPoint(x: 19.5732, y: 10.2275), control1: CGPoint(x: 18.4887, y: 15.8452), control2: CGPoint(x: 19.5732, y: 13.2702))
        p.addCurve(to: CGPoint(x: 19.3987, y: 8.1825), control1: CGPoint(x: 19.5732, y: 9.5182), control2: CGPoint(x: 19.5131, y: 8.8350))
        p.addLine(to: CGPoint(x: 19.3987, y: 8.1814))
        p.closeSubpath()
        return p.applying(CGAffineTransform(scaleX: rect.width / 20, y: rect.height / 20)
            .concatenating(CGAffineTransform(translationX: rect.minX, y: rect.minY)))
    }
}
