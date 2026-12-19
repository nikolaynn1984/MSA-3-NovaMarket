package main

import (
	"fmt"
	"net/http"
	"os"
	"strconv"
	"sync/atomic"
)

var (
	requestsTotal uint64
	leaked        [][]byte
)

func main() {
	leakMB := 10
	if v := os.Getenv("LEAK_MB"); v != "" {
		if n, err := strconv.Atoi(v); err == nil && n > 0 {
			leakMB = n
		}
	}

	http.HandleFunc("/", func(w http.ResponseWriter, r *http.Request) {
		if r.URL.Path != "/" {
			http.NotFound(w, r)
			return
		}
		atomic.AddUint64(&requestsTotal, 1)
		// утечка: каждый запрос держит leakMB мегабайт
		buf := make([]byte, leakMB*1024*1024)
		for i := range buf {
			buf[i] = byte(i % 256)
		}
		leaked = append(leaked, buf)
		fmt.Fprintln(w, "Hello, world!")
	})

	http.HandleFunc("/metrics", func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Content-Type", "text/plain; version=0.0.4; charset=utf-8")
		total := atomic.LoadUint64(&requestsTotal)
		fmt.Fprintln(w, "# HELP http_requests_total Total number of HTTP requests.")
		fmt.Fprintln(w, "# TYPE http_requests_total counter")
		fmt.Fprintf(w, "http_requests_total %d\n", total)
	})

	addr := ":8080"
	if v := os.Getenv("PORT"); v != "" {
		addr = ":" + v
	}
	if err := http.ListenAndServe(addr, nil); err != nil {
		panic(err)
	}
}
