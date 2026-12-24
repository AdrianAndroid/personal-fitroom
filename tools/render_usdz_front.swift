import Foundation
import SceneKit
import AppKit
import Metal

let a = CommandLine.arguments
guard a.count >= 5 else { print("usage: render <in.usdz> <out.png> W H [orthoMul]"); exit(1) }
let W = Int(a[3])!, H = Int(a[4])!
let orthoMul = a.count > 5 ? Double(a[5])! : 0.55

let url = URL(fileURLWithPath: a[1])
guard let scene = try? SCNScene(url: url, options: nil) else { print("load failed"); exit(2) }

scene.background.contents = NSColor.white

let (mn, mx) = scene.rootNode.boundingBox
let cx = (mn.x + mx.x) / 2
let cy = (mn.y + mx.y) / 2
let cz = (mn.z + mx.z) / 2
let hh = Double(mx.z - mn.z)
print("center \(cx),\(cy),\(cz) height \(hh)")

let amb = SCNNode()
amb.light = SCNLight()
amb.light!.type = .ambient
amb.light!.intensity = 700
amb.light!.color = NSColor(white: 0.92, alpha: 1)
scene.rootNode.addChildNode(amb)

let key = SCNNode()
key.light = SCNLight()
key.light!.type = .directional
key.light!.intensity = 850
key.position = SCNVector3(2, -4, 4)
key.look(at: SCNVector3(0, 0, 0.5), up: SCNVector3(0, 0, 1), localFront: SCNVector3(0, 0, -1))
scene.rootNode.addChildNode(key)

let fill = SCNNode()
fill.light = SCNLight()
fill.light!.type = .directional
fill.light!.intensity = 350
fill.position = SCNVector3(-3, -2, 3)
fill.look(at: SCNVector3(0, 0, 0.5), up: SCNVector3(0, 0, 1), localFront: SCNVector3(0, 0, -1))
scene.rootNode.addChildNode(fill)

let camNode = SCNNode()
let cam = SCNCamera()
cam.usesOrthographicProjection = true
cam.orthographicScale = hh * orthoMul
cam.zNear = 0.001
cam.zFar = 100
camNode.camera = cam
camNode.position = SCNVector3(Float(cx), Float(cy) - 6, Float(cz))
camNode.look(at: SCNVector3(cx, cy, cz), up: SCNVector3(0, 0, 1), localFront: SCNVector3(0, 0, -1))
scene.rootNode.addChildNode(camNode)

let device = MTLCreateSystemDefaultDevice()
let renderer = SCNRenderer(device: device, options: nil)
renderer.scene = scene
renderer.pointOfView = camNode
renderer.autoenablesDefaultLighting = false

let img = renderer.snapshot(atTime: 0, with: CGSize(width: W, height: H), antialiasingMode: .multisampling4X)
guard let tiff = img.tiffRepresentation,
      let rep = NSBitmapImageRep(data: tiff),
      let data = rep.representation(using: .png, properties: [:]) else { print("encode failed"); exit(3) }
try! data.write(to: URL(fileURLWithPath: a[2]))
print("ok \(rep.pixelsWide)x\(rep.pixelsHigh)")
