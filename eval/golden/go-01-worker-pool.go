package workerpool

import (
	"context"
	"errors"
	"sync"
)

type Pool struct {
	numWorkers int
	tasks      chan func() error
	wg         sync.WaitGroup
	ctx        context.Context
	cancel     context.CancelFunc
	stopped    bool
	mu         sync.Mutex
}

func New(numWorkers int, taskQueueSize int) *Pool {
	if numWorkers <= 0 {
		numWorkers = 1
	}
	if taskQueueSize < 0 {
		taskQueueSize = 0
	}
	return &Pool{
		numWorkers: numWorkers,
		tasks:      make(chan func() error, taskQueueSize),
	}
}

func (p *Pool) Start(ctx context.Context) {
	p.mu.Lock()
	p.ctx, p.cancel = context.WithCancel(ctx)
	p.mu.Unlock()

	for i := 0; i < p.numWorkers; i++ {
		p.wg.Add(1)
		go func() {
			defer p.wg.Done()
			for {
				select {
				case <-p.ctx.Done():
					return
				case task, ok := <-p.tasks:
					if !ok {
						return
					}
					_ = task()
				}
			}
		}()
	}
}

func (p *Pool) Submit(task func() error) error {
	p.mu.Lock()
	defer p.mu.Unlock()
	if p.stopped {
		return errors.New("pool stopped")
	}
	select {
	case <-p.ctx.Done():
		return p.ctx.Err()
	case p.tasks <- task:
		return nil
	}
}

func (p *Pool) Stop() error {
	p.mu.Lock()
	if p.stopped {
		p.mu.Unlock()
		return nil
	}
	p.stopped = true
	p.mu.Unlock()

	p.cancel()
	close(p.tasks)
	p.wg.Wait()
	return nil
}
