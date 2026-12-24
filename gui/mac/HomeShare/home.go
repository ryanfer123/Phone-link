// The SFTP namespace is virtual. Never pass a client path to a host-path server.
package main

import (
	"io"
	"io/fs"
	"os"
	"strings"
	"syscall"

	"github.com/pkg/sftp"
	"golang.org/x/sys/unix"
)

type home struct {
	dir    *os.File
	root   *os.Root
	device int32
}

func openHome(path string) (*home, error) {
	dir, err := os.Open(path)
	if err != nil {
		return nil, err
	}
	root, err := os.OpenRoot(path)
	if err != nil {
		dir.Close()
		return nil, err
	}
	h := &home{dir: dir, root: root}
	info, err := dir.Stat()
	if err != nil {
		h.close()
		return nil, err
	}
	h.device = info.Sys().(*syscall.Stat_t).Dev
	return h, nil
}
func (h *home) close() { h.root.Close(); h.dir.Close() }

func (h *home) allowed(i os.FileInfo) bool {
	return (i.IsDir() || i.Mode().IsRegular()) && i.Sys().(*syscall.Stat_t).Dev == h.device
}

// Darwin checks every component for links as part of the open. A prior Lstat
// alone would leave a race if a local program replaced an intermediate folder.
func (h *home) open(name string) (*os.File, os.FileInfo, error) {
	rel := strings.TrimPrefix(name, "/")
	if rel == "" {
		rel = "."
	}
	if !fs.ValidPath(rel) || strings.IndexByte(rel, 0) >= 0 {
		return nil, nil, os.ErrPermission
	}
	info, err := h.root.Lstat(rel)
	if err != nil || !h.allowed(info) {
		return nil, nil, os.ErrPermission
	}
	fd, err := unix.Openat(int(h.dir.Fd()), rel, unix.O_RDONLY|unix.O_NOFOLLOW_ANY|unix.O_CLOEXEC|unix.O_NONBLOCK, 0)
	if err != nil {
		return nil, nil, os.ErrPermission
	}
	f := os.NewFile(uintptr(fd), rel)
	actual, err := f.Stat()
	if err != nil || !os.SameFile(info, actual) || !h.allowed(actual) {
		f.Close()
		return nil, nil, os.ErrPermission
	}
	return f, actual, nil
}

type entry struct{ os.FileInfo }

func (i entry) Mode() os.FileMode { return i.FileInfo.Mode() &^ 0222 }
func (i entry) Sys() any          { return nil }

type listing []os.FileInfo

func (l listing) ListAt(out []os.FileInfo, off int64) (int, error) {
	if off < 0 || off >= int64(len(l)) {
		return 0, io.EOF
	}
	n := copy(out, l[off:])
	if n < len(out) {
		return n, io.EOF
	}
	return n, nil
}
func (h *home) Filelist(r *sftp.Request) (sftp.ListerAt, error) {
	if r.Method != "Stat" && r.Method != "List" {
		return nil, os.ErrPermission
	}
	f, info, err := h.open(r.Filepath)
	if err != nil {
		return nil, err
	}
	defer f.Close()
	if r.Method == "Stat" {
		return listing{entry{info}}, nil
	}
	if !info.IsDir() {
		return nil, os.ErrInvalid
	}
	names, err := f.Readdirnames(-1)
	if err != nil {
		return nil, os.ErrPermission
	}
	var items listing
	for _, name := range names {
		rel := name
		if f.Name() != "." {
			rel = f.Name() + "/" + name
		}
		i, err := h.root.Lstat(rel)
		if err == nil && h.allowed(i) {
			items = append(items, entry{i})
		}
	}
	return items, nil
}
func (h *home) Fileread(r *sftp.Request) (io.ReaderAt, error) {
	if r.Method != "Get" {
		return nil, os.ErrPermission
	}
	f, i, err := h.open(r.Filepath)
	if err != nil {
		return nil, err
	}
	if !i.Mode().IsRegular() {
		f.Close()
		return nil, os.ErrPermission
	}
	return f, nil
}
func (*home) Filewrite(*sftp.Request) (io.WriterAt, error) { return nil, os.ErrPermission }
func (*home) Filecmd(*sftp.Request) error                  { return os.ErrPermission }
