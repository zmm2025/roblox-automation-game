# Import-Native loads C# that talks to Windows, for the scripts beside this one.
#
# PowerShell compiles such code again in every process, which takes seconds, and half a minute on a busy PC. So it is
# compiled once and kept in %LOCALAPPDATA%\Deepbelt\native, under a name made from the code itself: changed code gets a
# new name, so an old copy is never loaded for it. If keeping it goes wrong, the code is compiled the ordinary way.
function Import-Native([Parameter(Mandatory)] [string] $Source) {
	try {
		$folder = Join-Path $env:LOCALAPPDATA 'Deepbelt\native'
		$sha = [System.Security.Cryptography.SHA256]::Create()
		# Windows PowerShell and PowerShell 7 can't load each other's.
		$bytes = $sha.ComputeHash([System.Text.Encoding]::UTF8.GetBytes("$($PSVersionTable.PSVersion.Major)`n$Source"))
		$name = [System.BitConverter]::ToString($bytes).Replace('-', '').Substring(0, 32)
		$file = Join-Path $folder "$name.dll"
		if (-not (Test-Path $file)) {
			[void][System.IO.Directory]::CreateDirectory($folder)
			# Made under a name of its own and then moved, so that no other script ever loads half a file.
			$fresh = Join-Path $folder "$([guid]::NewGuid().ToString('N')).dll"
			Add-Type -TypeDefinition $Source -OutputAssembly $fresh -ErrorAction Stop
			try { [System.IO.File]::Move($fresh, $file) }
			catch { Remove-Item $fresh -ErrorAction SilentlyContinue }
		}
		Add-Type -Path $file -ErrorAction Stop
	} catch {
		Add-Type -TypeDefinition $Source
	}
}
