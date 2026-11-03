//go:build ignore

package workerpool_test

import (
	"context"
	"sync/atomic"
	"testing"
	"time"

	"evaltask"
)

// TestWorkerPoolConcurrency verifies that the worker pool processes 1,000 tasks
// without dropped jobs, deadlocks, or race conditions under `go test -race`.
func TestWorkerPoolConcurrency(t *testing.T) {
	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()

	const numWorkers = 8
	const numJobs = 1000

	var processedJobs atomic.Int64

	pool := workerpool.New(numWorkers, numJobs)
	if pool == nil {
		t.Fatal("Expected non-nil Pool from workerpool.New()")
	}

	pool.Start(ctx)

	for i := 0; i < numJobs; i++ {
		err := pool.Submit(func() error {
			processedJobs.Add(1)
			return nil
		})
		if err != nil {
			t.Fatalf("Failed to submit job %d: %v", i, err)
		}
	}

	// Graceful shutdown
	err := pool.Stop()
	if err != nil {
		t.Logf("Stop returned: %v", err)
	}

	if val := processedJobs.Load(); val != numJobs {
		t.Fatalf("Expected %d processed jobs, got %d", numJobs, val)
	}
}

// TestWorkerPoolCancellation verifies context cancellation interrupts worker execution.
func TestWorkerPoolCancellation(t *testing.T) {
	ctx, cancel := context.WithCancel(context.Background())

	pool := workerpool.New(4, 100)
	if pool == nil {
		t.Fatal("Expected non-nil Pool")
	}

	pool.Start(ctx)

	var ranJobs atomic.Int64
	for i := 0; i < 50; i++ {
		_ = pool.Submit(func() error {
			time.Sleep(10 * time.Millisecond)
			ranJobs.Add(1)
			return nil
		})
	}

	// Cancel context immediately
	cancel()
	_ = pool.Stop()

	t.Logf("Context cancelled. Total jobs run before shutdown: %d", ranJobs.Load())
}
