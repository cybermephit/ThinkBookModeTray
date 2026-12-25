package main
import("os";"os/exec";"path/filepath";"syscall";"unsafe";_ "embed")
//go:embed ModeTray.ps1
var script []byte
func fail(e error){ p,_:=syscall.UTF16PtrFromString(e.Error()); t,_:=syscall.UTF16PtrFromString("ThinkBook Mode Tray"); syscall.NewLazyDLL("user32.dll").NewProc("MessageBoxW").Call(0,uintptr(unsafe.Pointer(p)),uintptr(unsafe.Pointer(t)),16) }
func main(){ exe,e:=os.Executable();if e!=nil{fail(e);return}; dir,e:=os.MkdirTemp("","ThinkBookModeTray-");if e!=nil{fail(e);return};defer os.RemoveAll(dir); p:=filepath.Join(dir,"ModeTray.ps1");if e=os.WriteFile(p,script,0600);e!=nil{fail(e);return};cmd:=exec.Command(filepath.Join(os.Getenv("SystemRoot"),"System32","WindowsPowerShell","v1.0","powershell.exe"),"-NoProfile","-STA","-ExecutionPolicy","RemoteSigned","-File",p);cmd.Env=append(os.Environ(),"THINKBOOK_TRAY_EXE="+exe);cmd.SysProcAttr=&syscall.SysProcAttr{HideWindow:true,CreationFlags:0x08000000};if out,e:=cmd.CombinedOutput();e!=nil{if len(out)>0{fail(&os.PathError{Op:string(out),Path:p,Err:e})}else{fail(e)}} }
