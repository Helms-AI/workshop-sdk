import Foundation
import WorkshopManifest

do {
    let output = try ManifestCommand().run(Array(CommandLine.arguments.dropFirst())) {
        try FileHandle.standardInput.read(upToCount: 33) ?? Data()
    }
    FileHandle.standardOutput.write(output)
} catch ManifestCommand.Failure.usage {
    FileHandle.standardError.write(Data("Expected validate, capabilities, resolve, migrate, sign or verify.\n".utf8))
    exit(64)
} catch {
    FileHandle.standardError.write(Data("Workshop rejected the release input.\n".utf8))
    exit(65)
}
