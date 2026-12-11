import Foundation

let delegate = HelperDelegate()
let listener = NSXPCListener(machServiceName: BlockerConstants.helperMachServiceName)
listener.delegate = delegate
listener.resume()

RunLoop.current.run()
