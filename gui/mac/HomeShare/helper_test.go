package main

import (
	"context"
	"encoding/json"
	"io"
	"net"
	"os"
	"os/exec"
	"path/filepath"
	"strconv"
	"testing"
	"time"

	"github.com/pkg/sftp"
	"golang.org/x/crypto/ssh"
)

// Set PHONELINK_TEST_HELPER to a built binary for an opt-in integration run.
// Its temporary HOME contains one synthetic sample, never user files.
func TestPackagedHelper(t *testing.T) {
	bin := os.Getenv("PHONELINK_TEST_HELPER")
	if bin == "" {
		t.Skip("no packaged helper provided")
	}
	root := t.TempDir()
	if err := os.WriteFile(filepath.Join(root, "sample"), []byte("synthetic"), 0600); err != nil {
		t.Fatal(err)
	}
	ctx, cancel := context.WithTimeout(context.Background(), 60*time.Second)
	defer cancel()
	cmd := exec.CommandContext(ctx, bin)
	cmd.Env = []string{"HOME=" + root}
	in, err := cmd.StdinPipe()
	if err != nil {
		t.Fatal(err)
	}
	out, err := cmd.StdoutPipe()
	if err != nil {
		t.Fatal(err)
	}
	if err = cmd.Start(); err != nil {
		t.Fatal(err)
	}
	defer in.Close()
	var info session
	if err = json.NewDecoder(out).Decode(&info); err != nil {
		t.Fatal("helper did not start on a private network")
	}
	if len(info.Password) != 16 || info.Port == 0 || !net.ParseIP(info.Address).IsPrivate() {
		t.Fatal("invalid launch response")
	}
	client, err := ssh.Dial("tcp", net.JoinHostPort(info.Address, strconv.Itoa(info.Port)), &ssh.ClientConfig{
		User: "galaxy", Auth: []ssh.AuthMethod{ssh.Password(info.Password)}, Timeout: 10 * time.Second,
		HostKeyCallback: func(_ string, _ net.Addr, k ssh.PublicKey) error {
			if ssh.FingerprintSHA256(k) != info.Fingerprint {
				return os.ErrPermission
			}
			return nil
		},
	})
	if err != nil {
		t.Fatalf("client connection failed (%T), process status %v", err, ctx.Err())
	}
	defer client.Close()
	c, err := sftp.NewClient(client)
	if err != nil {
		t.Fatal(err)
	}
	defer c.Close()
	f, err := c.Open("/sample")
	if err != nil {
		t.Fatal(err)
	}
	data, err := io.ReadAll(f)
	if err != nil || string(data) != "synthetic" {
		t.Fatal("sample mismatch")
	}
	f.Close()
	if _, err := c.Create("/new"); err == nil {
		t.Fatal("allowed a write")
	}
	in.Close()
	if err := cmd.Wait(); err != nil {
		t.Fatal("helper did not exit cleanly on EOF")
	}
	if _, err := c.Stat("/sample"); err == nil {
		t.Fatal("old client retained access")
	}
}
