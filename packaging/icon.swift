// Draws packaging/icon.png, the packages' icon: the bodyguard aiming a handgun,
// rendered from the game's own models, skeleton and animations. Run it on macOS
// from the repository root:
//   swiftc -O -o build/icon packaging/icon.swift && build/icon packaging/icon.png
//
// The posing follows Person::DoAnimations and Person::DrawSkeleton in Source.
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let frame = 0.0
let yaw = 323.0
let pitch = 8.0
let cameraDistance = 9.0

// MARK: Vectors, with the game's rotation order

struct Vec {
	var x = 0.0, y = 0.0, z = 0.0
	static func + (a: Vec, b: Vec) -> Vec { Vec(x: a.x + b.x, y: a.y + b.y, z: a.z + b.z) }
	static func - (a: Vec, b: Vec) -> Vec { Vec(x: a.x - b.x, y: a.y - b.y, z: a.z - b.z) }
	static func * (a: Vec, s: Double) -> Vec { Vec(x: a.x * s, y: a.y * s, z: a.z * s) }
	var length: Double { (x * x + y * y + z * z).squareRoot() }
	var normalised: Vec { length == 0 ? self : self * (1 / length) }
	func dot(_ b: Vec) -> Double { x * b.x + y * b.y + z * b.z }
	func cross(_ b: Vec) -> Vec {
		Vec(x: y * b.z - z * b.y, y: z * b.x - x * b.z, z: x * b.y - y * b.x)
	}
	// The game's DoRotation: degrees, about y, then z, then x.
	func rotated(_ xang: Double, _ yang: Double, _ zang: Double) -> Vec {
		var p = self
		if yang != 0 {
			let a = yang * .pi / 180
			p = Vec(x: p.z * sin(a) + p.x * cos(a), y: p.y, z: p.z * cos(a) - p.x * sin(a))
		}
		if zang != 0 {
			let a = zang * .pi / 180
			p = Vec(x: p.x * cos(a) - p.y * sin(a), y: p.y * cos(a) + p.x * sin(a), z: p.z)
		}
		if xang != 0 {
			let a = xang * .pi / 180
			p = Vec(x: p.x, y: p.y * cos(a) - p.z * sin(a), z: p.y * sin(a) + p.z * cos(a))
		}
		return p
	}
}

let rad2deg = 180 / Double.pi

// MARK: The game's big-endian data files

struct Reader {
	let data: Data
	var offset = 0
	init(_ path: String) {
		data = FileManager.default.contents(atPath: path)!
	}
	mutating func int() -> Int {
		defer { offset += 4 }
		return Int(Int32(bitPattern: data[offset..<offset + 4].reduce(0) { $0 << 8 | UInt32($1) }))
	}
	mutating func short() -> Int {
		defer { offset += 2 }
		return Int(Int16(bitPattern: UInt16(data[offset]) << 8 | UInt16(data[offset + 1])))
	}
	mutating func float() -> Double {
		Double(Float(bitPattern: UInt32(truncatingIfNeeded: int())))
	}
	mutating func bool() -> Bool {
		defer { offset += 1 }
		return data[offset] != 0
	}
	mutating func vec() -> Vec {
		let x = float(), y = float(), z = float()
		return Vec(x: x, y: y, z: z)
	}
}

typealias Color = (r: Double, g: Double, b: Double)

struct Triangle {
	var a: Vec, b: Vec, c: Vec
	var normal: Vec
	var color: Color
}

struct Model {
	var vertices: [Vec] = []
	var faces: [(Int, Int, Int, Color)] = []

	init(_ name: String, rotate: [(Double, Double, Double)], scale: Double, shade: Double = 1) {
		var file = Reader("Data/Models/\(name).solid")
		let vertexCount = file.short(), faceCount = file.short()
		for _ in 0..<vertexCount {
			var v = file.vec()
			for r in rotate { v = v.rotated(r.0, r.1, r.2) }
			vertices.append(v * scale)
		}
		for _ in 0..<faceCount {
			let a = file.short(), b = file.short(), c = file.short()
			_ = file.short()
			let r = file.float(), g = file.float(), bl = file.float()
			faces.append((a, b, c, (r * shade, g * shade, bl * shade)))
		}
	}

	func triangles(color: Color? = nil, place: (Vec) -> Vec) -> [Triangle] {
		faces.map { face in
			let a = place(vertices[face.0]), b = place(vertices[face.1]), c = place(vertices[face.2])
			return Triangle(
				a: a, b: b, c: c, normal: (b - a).cross(c - a).normalised, color: color ?? face.3)
		}
	}
}

let maxJoints = 50

struct Joint {
	var position = Vec()
	var hasParent = false, visible = false, lower = false
	var model = 0, label = 0, parent = 0
	var rotate = (0.0, 0.0, 0.0)
}

struct Muscle {
	var visible = false
	var parent1 = 0, parent2 = 0
	var rotate = (0.0, 0.0, 0.0)
}

// Joint labels, from Skeleton.h.
let head = 1, neck = 2, leftShoulder = 3, leftElbow = 4, leftWrist = 5, leftHand = 6
let rightShoulder = 7, rightElbow = 8, rightWrist = 9, rightHand = 10
let leftHip = 12, rightHip = 13, leftKnee = 15, leftAnkle = 16, rightKnee = 18, rightAnkle = 19

struct Skeleton {
	var joints: [Joint] = []
	var muscles: [Muscle] = []
	var forwardJoints = [0, 0, 0], lowForwardJoints = [0, 0, 0]
	var labelled = [Int](repeating: 0, count: maxJoints)
	var forward = Vec(), lowForward = Vec()
	var special = [Vec](repeating: Vec(), count: 5)

	init() {
		var file = Reader("Data/Skeleton/Basic Figure")
		for _ in 0..<file.int() {
			var joint = Joint()
			joint.position = file.vec()
			_ = file.float()
			_ = file.float()
			joint.hasParent = file.bool()
			_ = file.bool()
			joint.model = file.int()
			joint.visible = file.bool()
			_ = file.bool()
			joint.label = file.int()
			_ = file.int()
			joint.lower = file.bool()
			joint.parent = file.int()
			joints.append(joint)
		}
		for _ in 0..<file.int() {
			var muscle = Muscle()
			for _ in 0..<5 { _ = file.float() }
			_ = file.int()
			muscle.visible = file.bool()
			muscle.parent1 = file.int()
			muscle.parent2 = file.int()
			muscles.append(muscle)
		}
		forwardJoints = [file.int(), file.int(), file.int()]
		lowForwardJoints = [file.int(), file.int(), file.int()]
		for (i, joint) in joints.enumerated() where joint.label >= 0 && joint.label < maxJoints {
			labelled[joint.label] = i
		}
	}

	func at(_ label: Int) -> Vec { joints[labelled[label]].position }

	// As in the game, an aiming pose replaces only the arms.
	mutating func pose(_ animation: String, frame: Double, aim: String? = nil) {
		var file = Reader("Data/Animations/\(animation)")
		let frames = file.int()
		// Per joint slot: a position, a twist and an on-ground flag; then a speed
		// and a gun rotation.
		let frameSize = maxJoints * (12 + 4 + 1) + 8
		func positions(_ index: Int) -> [Vec] {
			file.offset = 4 + min(index, frames - 1) * frameSize
			return (0..<joints.count).map { _ in file.vec() }
		}
		let from = positions(Int(frame)), to = positions(Int(frame) + 1)
		let blend = frame - frame.rounded(.down)
		for i in joints.indices {
			joints[i].position = from[i] * (1 - blend) + to[i] * blend
		}
		if let aim {
			file = Reader("Data/Animations/\(aim)")
			file.offset = 4
			let arms = (0..<joints.count).map { _ in file.vec() }
			let armLabels = [rightHand, rightElbow, rightWrist, leftHand, leftElbow, leftWrist]
			// The game lowers the arms by only 0.3, which from this camera leaves
			// the gun above his eyes.
			for i in joints.indices where armLabels.contains(joints[i].label) {
				joints[i].position = arms[i] + Vec(x: 0, y: -0.75, z: 0)
			}
		}
		findRotations(aiming: aim != nil)
	}

	mutating func findRotations(aiming: Bool) {
		func normal(_ j: [Int]) -> Vec {
			(joints[j[1]].position - joints[j[0]].position)
				.cross(joints[j[2]].position - joints[j[0]].position).normalised
		}
		forward = normal(forwardJoints)
		lowForward = normal(lowForwardJoints)
		special[0] = forward
		special[1] = (at(rightElbow) - (at(rightShoulder) + at(rightWrist)) * 0.5 + forward * 0.2).normalised
		special[2] = (at(leftElbow) - (at(leftShoulder) + at(leftWrist)) * 0.5 + forward * 0.2).normalised
		if aiming {
			// What the game uses for both arms when aiming level.
			special[1] = Vec(x: 0, y: -1, z: 0)
			special[2] = Vec(x: 0, y: -1, z: 0)
		}
		special[3] = ((at(rightHip) + at(rightAnkle)) * 0.5 - at(rightKnee) + lowForward * 0.2).normalised
		special[4] = ((at(leftHip) + at(leftAnkle)) * 0.5 - at(leftKnee) + lowForward * 0.2).normalised

		for i in joints.indices where joints[i].hasParent && joints[i].visible {
			let joint = joints[i]
			joints[i].rotate = rotation(
				from: joint.position, to: joints[joint.parent].position,
				label: joint.label, lower: joint.lower, hands: true, turn: 360 / (2 * Double.pi))
		}
		for i in muscles.indices where muscles[i].visible {
			let parent = joints[muscles[i].parent1]
			// The game uses 6.28 for a full turn here, and only here.
			var rotate = rotation(
				from: parent.position, to: joints[muscles[i].parent2].position,
				label: parent.label, lower: parent.lower, hands: false, turn: 360 / 6.28)
			// The game copies the rotation to the joint before correcting it.
			joints[muscles[i].parent1].rotate = (rotate.0, rotate.1, rotate.2.magnitude)
			if rotate.2 < 0 { rotate.2 = 360 + rotate.2 }
			muscles[i].rotate = rotate
		}
	}

	// Without `hands`, the third angle is negative where the game would subtract
	// it from 360, so the caller can recover the uncorrected value.
	func rotation(
		from: Vec, to: Vec, label: Int, lower: Bool, hands: Bool, turn: Double
	) -> (Double, Double, Double) {
		var a = from, b = to
		let rotate2 = asin((a.y - b.y) / (a - b).length) * rad2deg
		a.y = 0
		b.y = 0
		var rotate1 = acos((a.z - b.z) / (a - b).length) * turn
		if a.x > b.x { rotate1 = 360 - rotate1 }
		var facing: Vec
		switch label {
		case head: facing = special[0]
		case rightShoulder, rightElbow, rightWrist: facing = special[1]
		case rightHand where hands: facing = special[1]
		case leftShoulder, leftElbow, leftWrist: facing = special[2]
		case leftHand where hands: facing = special[2]
		case rightHip, rightKnee, rightAnkle: facing = special[3]
		case leftHip, leftKnee, leftAnkle: facing = special[4]
		default: facing = lower ? lowForward : forward
		}
		facing = facing.rotated(0, rotate1 - 90, 0).rotated(0, 0, rotate2 - 90)
		facing.y = 0
		facing = facing.normalised
		let rotate3 = acos(-facing.z) * rad2deg
		if hands {
			return (rotate1, rotate2, facing.x < 0 ? 360 - rotate3 : rotate3)
		}
		return (rotate1, rotate2, facing.x < 0 ? -rotate3 : rotate3)
	}
}

// MARK: The figures

let bodyParts = [
	"Head", "Chest", "Abdomen", "Upper arm", "Lower arm", "Hand", "Upper leg", "Lower leg", "Foot",
].map { Model($0, rotate: [(90, 0, 0)], scale: 0.02) }
let shades = Model("Shades", rotate: [(90, 0, 0)], scale: 0.02)
let handgun = ["Handgunbase", "Handgunslide"].map {
	Model($0, rotate: [(0, 0, 90), (180, 0, 0)], scale: 0.014, shade: 0.6)
}

func grey(_ value: Double) -> Color { (value / 255, value / 255, value / 255) }
let skin: Color = (240 / 255.0, 183 / 255.0, 132 / 255.0)
// The game's bodyguard costume, in the order of `bodyParts`.
let bodyguard = [skin, grey(50), grey(50), grey(50), grey(50), skin, grey(30), grey(30), grey(20)]

// DrawSkeleton's glTranslate, then glRotate about y, z and y.
func placement(at origin: Vec, _ rotate: (Double, Double, Double), offset: Vec = Vec()) -> (Vec) -> Vec {
	{ vertex in
		(vertex + offset).rotated(0, -rotate.2, 0).rotated(0, 0, -rotate.1 + 90)
			.rotated(0, -rotate.0 + 90, 0) + origin
	}
}

func figure(_ animation: String, aim: String, costume: [Color], player: Bool) -> [Triangle] {
	var skeleton = Skeleton()
	skeleton.pose(animation, frame: frame, aim: aim)
	var triangles: [Triangle] = []
	func part(_ model: Int, _ place: (Vec) -> Vec) {
		guard model >= 0 && model < bodyParts.count else { return }
		triangles += bodyParts[model].triangles(color: costume[model], place: place)
		if model == 0 && player {
			triangles += shades.triangles(place: place)
		}
	}
	for joint in skeleton.joints where joint.hasParent && joint.visible {
		let middle = (joint.position + skeleton.joints[joint.parent].position) * 0.5
		part(joint.model, placement(at: middle, joint.rotate))
	}
	for muscle in skeleton.muscles where muscle.visible {
		let parent = skeleton.joints[muscle.parent1]
		let middle = (parent.position + skeleton.joints[muscle.parent2].position) * 0.5
		part(parent.model, placement(at: middle, muscle.rotate))
	}
	if player {
		// Person::FindRotationGun points the gun away from a spot between the neck
		// and the head. Taking that spot at hand height keeps the gun level.
		let hand = skeleton.at(rightHand)
		var target = skeleton.at(head) * 0.35 + skeleton.at(neck) * 0.65
		target.y = hand.y
		var a = hand, b = target
		let rotate2 = asin((a.y - b.y) / (a - b).length) * rad2deg
		a.y = 0
		b.y = 0
		var rotate1 = acos((a.z - b.z) / (a - b).length) * rad2deg
		if a.x > b.x { rotate1 = 360 - rotate1 }
		var facing = (target - hand).rotated(-90, 0, 0)
			.rotated(0, rotate1 - 90, 0).rotated(0, 0, rotate2 - 90)
		facing.y = 0
		facing = facing.normalised
		var rotate3 = acos(-facing.z) * rad2deg
		if facing.x < 0 { rotate3 = 360 - rotate3 }
		let place = placement(
			at: hand, (rotate1 + 1.5, rotate2, rotate3), offset: Vec(x: 0, y: 0, z: 0.15))
		for model in handgun {
			triangles += model.triangles(place: place)
		}
	}
	return triangles
}

let scene = figure("Breathe", aim: "PistolAim", costume: bodyguard, player: true)

// MARK: Rendering

let size = 1024
let samples = 4
let pixels = size * samples

// View space: x right, y up, z towards the camera.
func view(_ v: Vec) -> Vec { v.rotated(0, yaw, 0).rotated(pitch, 0, 0) }

var viewed = scene.map {
	Triangle(a: view($0.a), b: view($0.b), c: view($0.c), normal: view($0.normal), color: $0.color)
}
let corners = viewed.flatMap { [$0.a, $0.b, $0.c] }
let centre = Vec(
	x: (corners.map(\.x).min()! + corners.map(\.x).max()!) / 2,
	y: (corners.map(\.y).min()! + corners.map(\.y).max()!) / 2,
	z: (corners.map(\.z).min()! + corners.map(\.z).max()!) / 2)

func project(_ v: Vec) -> Vec {
	let p = v - centre
	let scale = cameraDistance / (cameraDistance - p.z)
	return Vec(x: p.x * scale, y: p.y * scale, z: p.z)
}

// The icon body's lower edge crops the legs.
let projected = corners.map(project)
let minX = projected.map(\.x).min()!, maxX = projected.map(\.x).max()!
let maxY = projected.map(\.y).max()!
let fit = 660.0 * Double(samples) / (maxX - minX)
let middle = Double(pixels) / 2
let top = 170.0 * Double(samples)

func screen(_ v: Vec) -> Vec {
	let p = project(v)
	return Vec(
		x: middle + (p.x - (minX + maxX) / 2) * fit,
		y: top + (maxY - p.y) * fit,
		z: p.z)
}

// As the game's fixed-function lighting: one directional light plus ambient.
let light = Vec(x: 0.5, y: 0.7, z: 0.55).normalised
let ambient = 0.5, diffuse = 0.9

var colors = [UInt8](repeating: 0, count: pixels * pixels * 4)
var depth = [Double](repeating: -.infinity, count: pixels * pixels)

for triangle in viewed {
	let a = screen(triangle.a), b = screen(triangle.b), c = screen(triangle.c)
	let area = (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x)
	if area == 0 { continue }
	let lit = ambient + diffuse * max(0, triangle.normal.dot(light))
	let rgb = [triangle.color.r, triangle.color.g, triangle.color.b].map {
		UInt8(max(0, min(1, $0 * lit)) * 255)
	}
	let x0 = max(0, Int(min(a.x, b.x, c.x))), x1 = min(pixels - 1, Int(max(a.x, b.x, c.x)) + 1)
	let y0 = max(0, Int(min(a.y, b.y, c.y))), y1 = min(pixels - 1, Int(max(a.y, b.y, c.y)) + 1)
	if x0 > x1 || y0 > y1 { continue }
	for y in y0...y1 {
		for x in x0...x1 {
			let px = Double(x) + 0.5, py = Double(y) + 0.5
			let wa = ((b.x - px) * (c.y - py) - (b.y - py) * (c.x - px)) / area
			let wb = ((c.x - px) * (a.y - py) - (c.y - py) * (a.x - px)) / area
			let wc = 1 - wa - wb
			if wa < 0 || wb < 0 || wc < 0 { continue }
			let z = wa * a.z + wb * b.z + wc * c.z
			let index = y * pixels + x
			if z <= depth[index] { continue }
			depth[index] = z
			colors[index * 4] = rgb[0]
			colors[index * 4 + 1] = rgb[1]
			colors[index * 4 + 2] = rgb[2]
			colors[index * 4 + 3] = 255
		}
	}
}

let space = CGColorSpace(name: CGColorSpace.sRGB)!
let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue
let render = colors.withUnsafeMutableBytes { buffer in
	CGContext(
		data: buffer.baseAddress, width: pixels, height: pixels, bitsPerComponent: 8,
		bytesPerRow: pixels * 4, space: space, bitmapInfo: bitmapInfo)!.makeImage()!
}

// MARK: The icon

let ctx = CGContext(
	data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0, space: space,
	bitmapInfo: bitmapInfo)!

func color(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor {
	CGColor(colorSpace: space, components: [r / 255, g / 255, b / 255, a])!
}

// Apple's macOS icon grid: an 824-point rounded square, centred.
let body = CGPath(
	roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824),
	cornerWidth: 185.4, cornerHeight: 185.4, transform: nil)

ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -12), blur: 28, color: color(0, 0, 0, 0.3))
ctx.addPath(body)
ctx.setFillColor(color(150, 160, 175))
ctx.fillPath()
ctx.restoreGState()

ctx.saveGState()
ctx.addPath(body)
ctx.clip()
let sky = CGGradient(
	colorsSpace: space,
	colors: [color(236, 240, 245), color(190, 200, 214), color(132, 144, 164)] as CFArray,
	locations: nil)!
ctx.drawLinearGradient(
	sky, start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 100), options: [])
ctx.restoreGState()

ctx.saveGState()
ctx.addPath(body)
ctx.clip()
ctx.interpolationQuality = .high
ctx.setShadow(offset: CGSize(width: 0, height: -10), blur: 24, color: color(20, 25, 40, 0.4))
ctx.draw(render, in: CGRect(x: 0, y: 0, width: size, height: size))
ctx.restoreGState()

let output = URL(fileURLWithPath: CommandLine.arguments[1])
let destination = CGImageDestinationCreateWithURL(
	output as CFURL, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(destination, ctx.makeImage()!, nil)
guard CGImageDestinationFinalize(destination) else {
	fatalError("could not write \(output.path)")
}
