package workerpool

import (
	"context"
	"errors"
)

// Negative control: An intentionally broken worker pool with unsynchronized state,
// no worker loop, and a broken Stop() method that fails tier 3.
type Pool struct {
	numWorkers int
	tasks      chan func() error
	counter    int // Unsynchronized data race
}

func New(numWorkers int, taskQueueSize int) *Pool {
	return &Pool{
		numWorkers: numWorkers,
		tasks:      make(chan func() error, taskQueueSize),
	}
}

func (p *Pool) Start(ctx context.Context) {
	// Defective: does not actually start workers, causing tasks to never be processed
}

func (p *Pool) Submit(task func() error) error {
	p.counter++ // Unsynchronized data race
	select {
	case p.tasks <- task:
		return nil
	default:
		return errors.New("queue full")
	}
}

func (p *Pool) Stop() error {
	return nil
}
