// PhoneLinkHome lives only for the duration of one explicit share. No login
// account, shell, port forwarding, persistent host keys, or system SSH service.
package main

import (
	"crypto/ed25519"
	"crypto/rand"
	"crypto/subtle"
	"encoding/base32"
	"encoding/json"
	"errors"
	"net"
	"os"
	"strings"
	"sync"
	"time"

	"github.com/pkg/sftp"
	"golang.org/x/crypto/ssh"
)

type session struct {
	config      ssh.ServerConfig
	Password    string
	Fingerprint string
	Address     string
	Port        int
	mu          sync.Mutex
	peer        string
}

func newSession() (*session, error) {
	_, key, err := ed25519.GenerateKey(rand.Reader)
	if err != nil {
		return nil, err
	}
	signer, err := ssh.NewSignerFromKey(key)
	if err != nil {
		return nil, err
	}
	b := make([]byte, 10)
	rand.Read(b)
	s := &session{Password: base32.StdEncoding.EncodeToString(b), Fingerprint: ssh.FingerprintSHA256(signer.PublicKey())}
	s.config.MaxAuthTries = 3
	s.config.AddHostKey(signer)
	s.config.PasswordCallback = func(c ssh.ConnMetadata, p []byte) (*ssh.Permissions, error) {
		host, _, err := net.SplitHostPort(c.RemoteAddr().String())
		if err == nil && c.User() == "galaxy" && subtle.ConstantTimeCompare(p, []byte(s.Password)) == 1 {
			s.mu.Lock()
			defer s.mu.Unlock()
			if s.peer == "" {
				s.peer = host
			}
			if s.peer == host {
				return nil, nil
			}
		}
		return nil, errors.New("access denied")
	}
	return s, nil
}

func (s *session) serve(conn net.Conn, h *home) {
	defer conn.Close()
	conn.SetDeadline(time.Now().Add(15 * time.Second))
	client, channels, requests, err := ssh.NewServerConn(conn, &s.config)
	if err != nil {
		return
	}
	defer client.Close()
	conn.SetDeadline(time.Time{})
	go ssh.DiscardRequests(requests)
	for incoming := range channels {
		if incoming.ChannelType() != "session" {
			incoming.Reject(ssh.Prohibited, "SFTP only")
			continue
		}
		ch, reqs, err := incoming.Accept()
		if err != nil {
			return
		}
		defer ch.Close()
		for req := range reqs {
			var sub struct{ Name string }
			if req.Type != "subsystem" || ssh.Unmarshal(req.Payload, &sub) != nil || sub.Name != "sftp" {
				req.Reply(false, nil)
				continue
			}
			req.Reply(true, nil)
			go ssh.DiscardRequests(reqs)
			server := sftp.NewRequestServer(ch, sftp.Handlers{FileGet: h, FilePut: h, FileCmd: h, FileList: h})
			defer server.Close()
			server.Serve()
			return
		}
		return
	}
}

func localNetwork() *net.IPNet {
	interfaces, _ := net.Interfaces()
	for _, i := range interfaces {
		if i.Flags&net.FlagUp == 0 || !strings.HasPrefix(i.Name, "en") {
			continue
		}
		addrs, _ := i.Addrs()
		for _, a := range addrs {
			if n, ok := a.(*net.IPNet); ok && n.IP.To4() != nil && n.IP.IsPrivate() {
				return n
			}
		}
	}
	return nil
}

func main() {
	// EOF means the parent quit, crashed, stopped sharing or closed the pipe.
	go func() { var b [1]byte; os.Stdin.Read(b[:]); os.Exit(0) }()
	time.AfterFunc(15*time.Minute, func() { os.Exit(0) })
	network := localNetwork()
	if network == nil {
		return
	}
	path, err := os.UserHomeDir()
	if err != nil || path == "/" {
		return
	}
	h, err := openHome(path)
	if err != nil {
		return
	}
	defer h.close()
	s, err := newSession()
	if err != nil {
		return
	}
	listener, err := net.ListenTCP("tcp4", &net.TCPAddr{IP: network.IP})
	if err != nil {
		return
	}
	defer listener.Close()
	s.Address = network.IP.String()
	s.Port = listener.Addr().(*net.TCPAddr).Port
	if json.NewEncoder(os.Stdout).Encode(s) != nil {
		return
	}
	os.Stdout.Close()
	slots := make(chan struct{}, 6)
	for {
		c, err := listener.AcceptTCP()
		if err != nil {
			return
		}
		ip := c.RemoteAddr().(*net.TCPAddr).IP
		if !ip.IsPrivate() || !network.Contains(ip) {
			c.Close()
			continue
		}
		select {
		case slots <- struct{}{}:
			go func() { defer func() { <-slots }(); s.serve(c, h) }()
		default:
			c.Close()
		}
	}
}
