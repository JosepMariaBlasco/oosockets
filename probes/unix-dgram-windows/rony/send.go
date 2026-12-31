package main
import ("net"; "os"; "fmt")
func main() { c, e := net.Dial("unix", os.Args[1]); if e != nil { fmt.Println(e); os.Exit(1) }; c.Write([]byte(os.Args[2])); c.Close() }
