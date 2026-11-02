"""Enforces Backlog -> Ready -> Running -> Review -> Done with mandatory human review gate."""
from __future__ import annotations

from dataclasses import dataclass, field
from enum import Enum


class CardState(str, Enum):
    BACKLOG = "Backlog"
    READY = "Ready"
    RUNNING = "Running"
    REVIEW = "Review"
    DONE = "Done"
    BLOCKED = "Blocked"


class TransitionError(RuntimeError):
    """Raised when an invalid or unauthorized workflow transition is attempted."""


@dataclass
class KandevReviewGate:
    """State machine preventing autonomous agents from bypassing human Review."""

    task_id: str
    state: CardState = CardState.BACKLOG
    test_passed: bool = False
    human_approved_by: str | None = None
    history: list[str] = field(default_factory=list)

    def transition(self, target: CardState, *, actor: str = "agent", approval_token: str | None = None) -> CardState:
        if target == CardState.DONE:
            if self.state != CardState.REVIEW:
                raise TransitionError(
                    f"Cannot transition {self.task_id} from {self.state.value} directly to Done; must pass through Review."
                )
            if actor == "agent" or not approval_token:
                raise TransitionError(
                    f"Agent '{actor}' is forbidden from marking {self.task_id} as Done; explicit human approval_token required."
                )
            if not self.test_passed:
                raise TransitionError(
                    f"Cannot mark {self.task_id} as Done when independent verification test_passed is False."
                )
            self.human_approved_by = actor

        if target == CardState.REVIEW and self.state == CardState.RUNNING and not self.test_passed:
            raise TransitionError(f"Cannot move {self.task_id} to Review before test_passed is True.")

        self.history.append(f"{self.state.value}->{target.value}:{actor}")
        self.state = target
        return self.state
