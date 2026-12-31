param($path, $text)
$s = [System.Net.Sockets.Socket]::new([System.Net.Sockets.AddressFamily]::Unix, [System.Net.Sockets.SocketType]::Stream, [System.Net.Sockets.ProtocolType]::Unspecified)
$s.Connect([System.Net.Sockets.UnixDomainSocketEndPoint]::new($path)); [void]$s.Send([System.Text.Encoding]::UTF8.GetBytes($text)); $s.Close()
