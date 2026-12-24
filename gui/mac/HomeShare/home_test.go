package main

import (
	"io"
	"net"
	"os"
	"path/filepath"
	"testing"

	"github.com/pkg/sftp"
	"golang.org/x/crypto/ssh"
	"golang.org/x/sys/unix"
)

func TestReadOnly(t *testing.T) {
	root := t.TempDir()
	outside := t.TempDir()
	must := func(e error) {
		t.Helper()
		if e != nil {
			t.Fatal(e)
		}
	}
	must(os.WriteFile(filepath.Join(outside, "outside"), []byte("outside"), 0600))
	must(os.Mkdir(filepath.Join(root, "Documents"), 0700))
	must(os.WriteFile(filepath.Join(root, "Documents", "Hello 한.txt"), []byte("test download"), 0600))
	must(os.Symlink(outside, filepath.Join(root, "escape")))
	must(os.Symlink("Documents", filepath.Join(root, "link")))
	must(unix.Mkfifo(filepath.Join(root, "pipe"), 0600))
	h, err := openHome(root)
	must(err)
	defer h.close()
	s, err := newSession()
	must(err)
	addr, err := net.Listen("tcp4", "127.0.0.1:0")
	must(err)
	defer addr.Close()
	dial := func(p string) (*ssh.Client, error) {
		go func() {
			conn, e := addr.Accept()
			if e == nil {
				s.serve(conn, h)
			}
		}()
		return ssh.Dial("tcp", addr.Addr().String(), &ssh.ClientConfig{User: "galaxy", Auth: []ssh.AuthMethod{ssh.Password(p)}, HostKeyCallback: func(_ string, _ net.Addr, k ssh.PublicKey) error {
			if ssh.FingerprintSHA256(k) != s.Fingerprint {
				return os.ErrPermission
			}
			return nil
		}})
	}
	if c, e := dial("wrong"); e == nil {
		c.Close()
		t.Fatal("bad login allowed")
	}
	client, err := dial(s.Password)
	must(err)
	defer client.Close()
	sh, err := client.NewSession()
	must(err)
	if sh.Shell() == nil {
		t.Fatal("shell allowed")
	}
	sh.Close()
	client.Close()
	client, err = dial(s.Password)
	must(err)
	defer client.Close()
	c, err := sftp.NewClient(client)
	must(err)
	defer c.Close()
	list, err := c.ReadDir("/")
	must(err)
	if len(list) != 1 || list[0].Name() != "Documents" || !list[0].IsDir() {
		t.Fatalf("unexpected listing %v", list)
	}
	name := "/Documents/Hello 한.txt"
	f, err := c.Open(name)
	must(err)
	b, err := io.ReadAll(f)
	must(err)
	must(f.Close())
	if string(b) != "test download" {
		t.Fatal("content mismatch")
	}
	for _, path := range []string{"/escape/outside", "/link/Hello 한.txt", "/pipe", "/../outside", outside + "/outside"} {
		if _, err := c.Open(path); err == nil {
			t.Fatalf("opened %s", path)
		}
	}
	if _, err := c.Create(name); err == nil {
		t.Fatal("overwrote file")
	}
	if _, err := c.OpenFile(name, os.O_RDWR); err == nil {
		t.Fatal("opened for writing")
	}
	for _, err := range []error{c.Remove(name), c.Mkdir("/foo"), c.Rename(name, "/new"), c.Symlink(name, "/copy"), c.Chmod(name, 0777), c.Truncate(name, 1)} {
		if err == nil {
			t.Fatal("file mutation accepted")
		}
	}
	b, err = os.ReadFile(filepath.Join(root, name))
	must(err)
	if string(b) != "test download" {
		t.Fatal("file changed")
	}
}
