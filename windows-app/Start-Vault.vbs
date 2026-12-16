' Local File Vault - Windows Silent Desktop Window Launcher (Zero Console, No Node.js Install Needed)
Option Explicit

Dim fso, shell, scriptDir, nodeExe, serverJs, appDataRoot, storeDir, cmd, i, ready
Set fso = CreateObject("Scripting.FileSystemObject")
Set shell = CreateObject("WScript.Shell")

scriptDir = fso.GetParentFolderName(WScript.ScriptFullName)

If fso.FileExists(scriptDir & "\runtime\node.exe") Then
  nodeExe = scriptDir & "\runtime\node.exe"
Else
  nodeExe = "node.exe"
End If

If fso.FileExists(scriptDir & "\server\server.js") Then
  serverJs = scriptDir & "\server\server.js"
ElseIf fso.FileExists(scriptDir & "\..\server.js") Then
  serverJs = fso.GetAbsolutePathName(scriptDir & "\..\server.js")
Else
  MsgBox "server.js not found. Please extract the full ZIP archive first.", vbCritical, "Local File Vault"
  WScript.Quit 1
End If

appDataRoot = shell.ExpandEnvironmentStrings("%APPDATA%") & "\LocalFileVault"
If Not fso.FolderExists(appDataRoot) Then
  fso.CreateFolder(appDataRoot)
End If
storeDir = appDataRoot & "\vault-store"

Function IsServerUp()
  On Error Resume Next
  Dim req
  Set req = CreateObject("MSXML2.XMLHTTP")
  req.Open "GET", "http://127.0.0.1:7788/api/status", False
  req.Send
  IsServerUp = (Err.Number = 0 And req.Status = 200)
  Err.Clear
  On Error GoTo 0
End Function

If Not IsServerUp() Then
  Dim env
  Set env = shell.Environment("Process")
  env("VAULT_STORE_DIR") = storeDir
  env("PORT") = "7788"
  cmd = """" & nodeExe & """ --max-old-space-size=256 --optimize-for-size --no-compilation-cache """ & serverJs & """"
  On Error Resume Next
  shell.Run cmd, 0, False
  If Err.Number <> 0 Then
    MsgBox "Failed to start local Vault server. Please make sure runtime\node.exe exists or Node.js 18+ is installed." & vbCrLf & Err.Description, vbCritical, "Local File Vault"
    WScript.Quit 1
  End If
  On Error GoTo 0

  ready = False
  For i = 1 To 45
    WScript.Sleep 200
    If IsServerUp() Then
      ready = True
      Exit For
    End If
  Next
  If Not ready Then
    MsgBox "Local Vault server timed out on port 7788. Please check firewall or port availability.", vbExclamation, "Local File Vault"
    WScript.Quit 1
  End If
End If

Dim edgePaths, chromePaths, p, launched
launched = False
edgePaths = Array( _
  shell.ExpandEnvironmentStrings("%ProgramFiles(x86)%") & "\Microsoft\Edge\Application\msedge.exe", _
  shell.ExpandEnvironmentStrings("%ProgramFiles%") & "\Microsoft\Edge\Application\msedge.exe", _
  shell.ExpandEnvironmentStrings("%LOCALAPPDATA%") & "\Microsoft\Edge\Application\msedge.exe" _
)
chromePaths = Array( _
  shell.ExpandEnvironmentStrings("%ProgramFiles%") & "\Google\Chrome\Application\chrome.exe", _
  shell.ExpandEnvironmentStrings("%ProgramFiles(x86)%") & "\Google\Chrome\Application\chrome.exe", _
  shell.ExpandEnvironmentStrings("%LOCALAPPDATA%") & "\Google\Chrome\Application\chrome.exe" _
)

For Each p In edgePaths
  If fso.FileExists(p) Then
    shell.Run """" & p & """ --app=http://127.0.0.1:7788/?app=1 --window-size=1400,880", 1, False
    launched = True
    Exit For
  End If
Next

If Not launched Then
  For Each p In chromePaths
    If fso.FileExists(p) Then
      shell.Run """" & p & """ --app=http://127.0.0.1:7788/?app=1 --window-size=1400,880", 1, False
      launched = True
      Exit For
    End If
  Next
End If

If Not launched Then
  shell.Run "http://127.0.0.1:7788/", 1, False
End If
