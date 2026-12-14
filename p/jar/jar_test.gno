package goaljar

import (
	"strings"
	"testing"
)

const (
	creator = "g1creator"
	alice   = "g1alice"
	bob     = "g1bob"
)

// newTestJar builds a jar: target 1000, created at height 100,
// deadline at height 200.
func newTestJar(t *testing.T) *Jar {
	t.Helper()
	j, err := NewJar(1, "Rainy day fund", creator, 1000, 200, 100)
	if err != nil {
		t.Fatalf("NewJar: unexpected error: %v", err)
	}
	return j
}

func mustChipIn(t *testing.T, j *Jar, who string, amount, now int64) {
	t.Helper()
	if err := j.ChipIn(who, amount, now); err != nil {
		t.Fatalf("ChipIn(%s, %d): unexpected error: %v", who, amount, err)
	}
}

func TestNewJar(t *testing.T) {
	j := newTestJar(t)
	if j.ID() != 1 || j.Name() != "Rainy day fund" || j.Creator() != creator {
		t.Fatalf("unexpected jar identity: id=%d name=%q creator=%q", j.ID(), j.Name(), j.Creator())
	}
	if j.Target() != 1000 || j.Deadline() != 200 {
		t.Fatalf("unexpected target/deadline: %d/%d", j.Target(), j.Deadline())
	}
	if j.Raised() != 0 || j.Pot() != 0 || j.Released() || j.GoalReached() {
		t.Fatalf("new jar should start empty, unreleased, unfunded")
	}
	if got := j.Status(100); got != "open" {
		t.Fatalf("Status(100) = %q, want %q", got, "open")
	}
}

func TestNewJarValidation(t *testing.T) {
	cases := []struct {
		name     string
		jarName  string
		creator  string
		target   int64
		deadline int64
		now      int64
	}{
		{"empty name", "", creator, 1000, 200, 100},
		{"blank name", "   ", creator, 1000, 200, 100},
		{"empty creator", "Jar", "", 1000, 200, 100},
		{"zero target", "Jar", creator, 0, 200, 100},
		{"negative target", "Jar", creator, -5, 200, 100},
		{"deadline now", "Jar", creator, 1000, 100, 100},
		{"deadline past", "Jar", creator, 1000, 99, 100},
	}
	for _, c := range cases {
		if _, err := NewJar(1, c.jarName, c.creator, c.target, c.deadline, c.now); err == nil {
			t.Fatalf("%s: expected error, got nil", c.name)
		}
	}
}

func TestChipIn(t *testing.T) {
	j := newTestJar(t)
	mustChipIn(t, j, alice, 400, 100)
	mustChipIn(t, j, bob, 250, 150)
	mustChipIn(t, j, alice, 100, 199) // repeat contributor, last open height

	if j.Raised() != 750 || j.Pot() != 750 {
		t.Fatalf("Raised/Pot = %d/%d, want 750/750", j.Raised(), j.Pot())
	}
	if j.ContributionOf(alice) != 500 || j.ContributionOf(bob) != 250 {
		t.Fatalf("contributions = %d/%d, want 500/250",
			j.ContributionOf(alice), j.ContributionOf(bob))
	}
	if j.ContributionOf("g1nobody") != 0 {
		t.Fatalf("unknown contributor should have 0")
	}
	got := j.Contributors()
	if len(got) != 2 || got[0] != alice || got[1] != bob {
		t.Fatalf("Contributors = %v, want [%s %s] in first-chip-in order", got, alice, bob)
	}
	if j.GoalReached() {
		t.Fatalf("750 < 1000: goal must not be reached")
	}
	if got := j.ProgressPercent(); got != 75 {
		t.Fatalf("ProgressPercent = %d, want 75", got)
	}
}

func TestChipInValidation(t *testing.T) {
	j := newTestJar(t)
	if err := j.ChipIn(alice, 0, 100); err == nil {
		t.Fatalf("zero amount: expected error")
	}
	if err := j.ChipIn(alice, -10, 100); err == nil {
		t.Fatalf("negative amount: expected error")
	}
	if err := j.ChipIn("", 10, 100); err == nil {
		t.Fatalf("empty contributor: expected error")
	}
	if err := j.ChipIn(alice, 10, 200); err == nil {
		t.Fatalf("chip-in at deadline height: expected error")
	}
	if err := j.ChipIn(alice, 10, 500); err == nil {
		t.Fatalf("chip-in after deadline: expected error")
	}
	if j.Raised() != 0 {
		t.Fatalf("failed chip-ins must not change state, Raised = %d", j.Raised())
	}
}

func TestChipInOverTarget(t *testing.T) {
	j := newTestJar(t)
	mustChipIn(t, j, alice, 900, 100)
	mustChipIn(t, j, bob, 300, 100) // overshoots the 1000 target
	if !j.GoalReached() {
		t.Fatalf("1200 >= 1000: goal must be reached")
	}
	if j.Raised() != 1200 {
		t.Fatalf("Raised = %d, want 1200 (excess stays in the pot)", j.Raised())
	}
	if got := j.ProgressPercent(); got != 120 {
		t.Fatalf("ProgressPercent = %d, want 120", got)
	}
	if got := j.Status(100); got != "funded" {
		t.Fatalf("Status = %q, want %q", got, "funded")
	}
}

func TestRelease(t *testing.T) {
	j := newTestJar(t)
	mustChipIn(t, j, alice, 600, 100)
	mustChipIn(t, j, bob, 400, 100)

	pot, err := j.Release(creator, 150)
	if err != nil {
		t.Fatalf("Release: unexpected error: %v", err)
	}
	if pot != 1000 {
		t.Fatalf("Release pot = %d, want 1000", pot)
	}
	if !j.Released() {
		t.Fatalf("jar should be marked released")
	}
	if got := j.Status(150); got != "released" {
		t.Fatalf("Status = %q, want %q", got, "released")
	}
}

func TestReleaseAfterDeadlineWhenFunded(t *testing.T) {
	j := newTestJar(t)
	mustChipIn(t, j, alice, 1000, 199) // reaches the goal just in time
	if _, err := j.Release(creator, 10_000); err != nil {
		t.Fatalf("release after deadline of a funded jar should work: %v", err)
	}
}

func TestReleaseFailures(t *testing.T) {
	j := newTestJar(t)
	mustChipIn(t, j, alice, 500, 100)

	// Goal not reached yet.
	if _, err := j.Release(creator, 100); err == nil {
		t.Fatalf("early release (goal not reached): expected error")
	}
	// Non-creator, even once funded.
	mustChipIn(t, j, bob, 500, 100)
	if _, err := j.Release(alice, 100); err == nil {
		t.Fatalf("release by contributor: expected error")
	}
	if _, err := j.Release("g1stranger", 100); err == nil {
		t.Fatalf("release by stranger: expected error")
	}
	if j.Released() {
		t.Fatalf("failed releases must not mark the jar released")
	}
	// The real release, then a second one.
	if _, err := j.Release(creator, 100); err != nil {
		t.Fatalf("Release: unexpected error: %v", err)
	}
	if _, err := j.Release(creator, 100); err == nil {
		t.Fatalf("double release: expected error")
	}
	// Nothing moves after release.
	if err := j.ChipIn(alice, 10, 100); err == nil {
		t.Fatalf("chip-in after release: expected error")
	}
	if _, err := j.Refund(alice, 300); err == nil {
		t.Fatalf("refund after release: expected error")
	}
}

func TestRefund(t *testing.T) {
	j := newTestJar(t)
	mustChipIn(t, j, alice, 300, 100)
	mustChipIn(t, j, bob, 200, 100)
	// Goal missed: 500 < 1000. Deadline is height 200.

	amount, err := j.Refund(alice, 200)
	if err != nil {
		t.Fatalf("Refund: unexpected error: %v", err)
	}
	if amount != 300 {
		t.Fatalf("Refund = %d, want exactly alice's 300", amount)
	}
	if j.Pot() != 200 || j.Raised() != 500 || j.RefundedTotal() != 300 {
		t.Fatalf("accounting off: Pot=%d Raised=%d Refunded=%d, want 200/500/300",
			j.Pot(), j.Raised(), j.RefundedTotal())
	}
	if !j.IsRefunded(alice) || j.RefundableOf(alice) != 0 {
		t.Fatalf("alice should be marked refunded with 0 refundable left")
	}
	if j.RefundableOf(bob) != 200 {
		t.Fatalf("bob's refundable should be untouched at 200, got %d", j.RefundableOf(bob))
	}

	amount, err = j.Refund(bob, 250)
	if err != nil {
		t.Fatalf("Refund(bob): unexpected error: %v", err)
	}
	if amount != 200 || j.Pot() != 0 {
		t.Fatalf("bob refund = %d, Pot = %d; want 200 and 0", amount, j.Pot())
	}
}

func TestRefundFailures(t *testing.T) {
	j := newTestJar(t)
	mustChipIn(t, j, alice, 300, 100)

	// Too early: deadline not passed.
	if _, err := j.Refund(alice, 199); err == nil {
		t.Fatalf("refund before deadline: expected error")
	}
	// Stranger has nothing to refund.
	if _, err := j.Refund("g1stranger", 200); err == nil {
		t.Fatalf("refund by non-contributor: expected error")
	}
	// First refund works, second must fail.
	if _, err := j.Refund(alice, 200); err != nil {
		t.Fatalf("Refund: unexpected error: %v", err)
	}
	if _, err := j.Refund(alice, 201); err == nil {
		t.Fatalf("double refund: expected error")
	}
}

func TestRefundBlockedWhenGoalReached(t *testing.T) {
	j := newTestJar(t)
	mustChipIn(t, j, alice, 1000, 100)
	if _, err := j.Refund(alice, 500); err == nil {
		t.Fatalf("refund of a funded jar: expected error")
	}
	if got := j.Status(500); got != "funded" {
		t.Fatalf("Status = %q, want %q (funded jars never expire)", got, "funded")
	}
	if j.Expired(500) {
		t.Fatalf("funded jar must never report Expired")
	}
}

func TestExpiredAndStatus(t *testing.T) {
	j := newTestJar(t)
	mustChipIn(t, j, alice, 10, 100)
	if j.Expired(199) {
		t.Fatalf("jar must not be expired before its deadline")
	}
	if !j.Expired(200) {
		t.Fatalf("jar should be expired at its deadline when the goal is missed")
	}
	if got := j.Status(200); got != "expired" {
		t.Fatalf("Status(200) = %q, want %q", got, "expired")
	}
}

func TestProgressBar(t *testing.T) {
	j := newTestJar(t)
	if got := j.ProgressBar(20); got != strings.Repeat("░", 20) {
		t.Fatalf("empty bar = %q, want 20 light blocks", got)
	}
	mustChipIn(t, j, alice, 250, 100) // 25%
	if got := j.ProgressBar(20); got != strings.Repeat("█", 5)+strings.Repeat("░", 15) {
		t.Fatalf("25%% bar = %q, want 5 filled + 15 light", got)
	}
	mustChipIn(t, j, alice, 2000, 100) // way past the goal: bar caps at full
	if got := j.ProgressBar(10); got != strings.Repeat("█", 10) {
		t.Fatalf("over-funded bar = %q, want 10 filled blocks", got)
	}
	if got := j.ProgressBar(0); got != "" {
		t.Fatalf("zero-width bar = %q, want empty", got)
	}
}
