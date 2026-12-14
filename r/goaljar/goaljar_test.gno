package goaljar

import (
	"chain"
	"chain/banker"
	"strings"
	"testing"

	jar "gno.land/p/demo/goaljar"
)

// Deterministic, valid bech32 addresses (the same test addresses the
// gno examples use).
var (
	creatorAddr  = address("g1wdjkuer9wgc47h6lta047h6lta047h6l56jtjc")
	aliceAddr    = address("g1wfjkx6tsd9jkuap3ta047h6lta047h6lkk20gv")
	bobAddr      = address("g1dmt3sa5ucvecxuhf3j6ne5r0e3z4x7h6c03xc0")
	strangerAddr = address("g1akeqsvhucjt8gf5yupyzjxsjd29wv8fayng37c")
)

func pkgAddr() address {
	return chain.PackageAddress("gno.land/r/demo/goaljar")
}

func resetState() {
	jars = make(map[int]*jar.Jar)
	jarCount = 0
}

// setup resets the realm state and funds the realm, so Release and
// Refund payouts have a balance to draw on (the pattern the
// atomicswap example tests use). NOTE: testing.SetRealm, SetHeight
// and SetOriginSend only take effect when called directly in the
// test function's own body, so tests do those inline.
func setup() {
	resetState()
	testing.IssueCoins(pkgAddr(), chain.Coins{{Denom: "ugnot", Amount: 100_000_000}})
}

func balanceOf(cur realm, addr address) int64 {
	b := banker.NewBanker(banker.BankerTypeRealmSend, cur)
	return b.GetCoin(addr, "ugnot")
}

// expectAbort runs f and fails the test unless f aborts with a
// message containing substr. Set the caller/height/send inline
// before calling expectAbort; f should contain only the realm call.
func expectAbort(t *testing.T, substr string, f func()) {
	t.Helper()
	r := revive(f)
	if r == nil {
		t.Fatalf("expected abort containing %q, but the call succeeded", substr)
	}
	msg := abortText(r)
	if !strings.Contains(msg, substr) {
		t.Fatalf("expected abort containing %q, got %q", substr, msg)
	}
}

func abortText(r any) string {
	switch v := r.(type) {
	case error:
		return v.Error()
	case string:
		return v
	default:
		return ""
	}
}

func TestLifecycleRelease(cur realm, t *testing.T) {
	setup()
	testing.SetHeight(100)

	// Creator opens a jar: target 1000 ugnot, deadline height 200.
	testing.SetRealm(testing.NewUserRealm(creatorAddr))
	id := CreateJar(cross(cur), "Rainy day fund", 1000, 200)
	if id != 1 {
		t.Fatalf("first jar id = %d, want 1", id)
	}
	if got := JarCount(cross(cur)); got != 1 {
		t.Fatalf("JarCount = %d, want 1", got)
	}

	// Two contributors fill it exactly.
	testing.SetRealm(testing.NewUserRealm(aliceAddr))
	testing.SetOriginSend(chain.Coins{{Denom: "ugnot", Amount: 600}})
	ChipIn(cross(cur), id)
	testing.SetRealm(testing.NewUserRealm(bobAddr))
	testing.SetOriginSend(chain.Coins{{Denom: "ugnot", Amount: 400}})
	ChipIn(cross(cur), id)

	j := jars[id]
	if j.Raised() != 1000 || !j.GoalReached() {
		t.Fatalf("after chip-ins: Raised = %d, GoalReached = %v; want 1000/true",
			j.Raised(), j.GoalReached())
	}
	if j.ContributionOf(aliceAddr.String()) != 600 || j.ContributionOf(bobAddr.String()) != 400 {
		t.Fatalf("contributions = %d/%d, want 600/400",
			j.ContributionOf(aliceAddr.String()), j.ContributionOf(bobAddr.String()))
	}

	// Only the creator may release.
	testing.SetRealm(testing.NewUserRealm(aliceAddr))
	expectAbort(t, "only the creator", func() {
		Release(cross(cur), id)
	})
	if j.Released() {
		t.Fatalf("failed release must not mark the jar released")
	}

	// The creator releases; the pot lands in their account.
	before := balanceOf(cur, creatorAddr)
	testing.SetRealm(testing.NewUserRealm(creatorAddr))
	pot := Release(cross(cur), id)
	if pot != 1000 {
		t.Fatalf("Release returned %d, want 1000", pot)
	}
	if got := balanceOf(cur, creatorAddr); got != before+1000 {
		t.Fatalf("creator balance = %d, want %d (+1000 pot)", got, before+1000)
	}
	if !j.Released() {
		t.Fatalf("jar should be marked released")
	}

	// A released jar is closed for everything.
	testing.SetRealm(testing.NewUserRealm(aliceAddr))
	testing.SetOriginSend(chain.Coins{{Denom: "ugnot", Amount: 10}})
	expectAbort(t, "already released", func() {
		ChipIn(cross(cur), id)
	})
	testing.SetRealm(testing.NewUserRealm(creatorAddr))
	expectAbort(t, "already released", func() {
		Release(cross(cur), id)
	})
}

func TestRefundFlow(cur realm, t *testing.T) {
	setup()
	testing.SetHeight(100)

	testing.SetRealm(testing.NewUserRealm(creatorAddr))
	id := CreateJar(cross(cur), "New bike", 5000, 200)
	testing.SetRealm(testing.NewUserRealm(aliceAddr))
	testing.SetOriginSend(chain.Coins{{Denom: "ugnot", Amount: 300}})
	ChipIn(cross(cur), id)
	testing.SetRealm(testing.NewUserRealm(bobAddr))
	testing.SetOriginSend(chain.Coins{{Denom: "ugnot", Amount: 200}})
	ChipIn(cross(cur), id)

	// Too early: the deadline has not passed.
	testing.SetRealm(testing.NewUserRealm(aliceAddr))
	expectAbort(t, "deadline has not passed", func() {
		Refund(cross(cur), id)
	})
	// The creator cannot release an unfunded jar either.
	testing.SetRealm(testing.NewUserRealm(creatorAddr))
	expectAbort(t, "goal not reached", func() {
		Release(cross(cur), id)
	})

	// Deadline passes with the goal missed: refunds open.
	testing.SetHeight(200)

	aliceBefore := balanceOf(cur, aliceAddr)
	testing.SetRealm(testing.NewUserRealm(aliceAddr))
	amount := Refund(cross(cur), id)
	if amount != 300 {
		t.Fatalf("Refund returned %d, want exactly alice's 300", amount)
	}
	if got := balanceOf(cur, aliceAddr); got != aliceBefore+300 {
		t.Fatalf("alice balance = %d, want %d (+300 refund)", got, aliceBefore+300)
	}

	// No double refunds, and strangers have nothing to take.
	testing.SetRealm(testing.NewUserRealm(aliceAddr))
	expectAbort(t, "already refunded", func() {
		Refund(cross(cur), id)
	})
	testing.SetRealm(testing.NewUserRealm(strangerAddr))
	expectAbort(t, "no contribution", func() {
		Refund(cross(cur), id)
	})

	// Bob takes his exact share; the jar ends empty.
	testing.SetRealm(testing.NewUserRealm(bobAddr))
	if amount := Refund(cross(cur), id); amount != 200 {
		t.Fatalf("bob Refund returned %d, want 200", amount)
	}
	if jars[id].Pot() != 0 {
		t.Fatalf("jar pot = %d after all refunds, want 0", jars[id].Pot())
	}

	// Chip-ins are closed after the deadline too.
	testing.SetRealm(testing.NewUserRealm(aliceAddr))
	testing.SetOriginSend(chain.Coins{{Denom: "ugnot", Amount: 10}})
	expectAbort(t, "closed for contributions", func() {
		ChipIn(cross(cur), id)
	})
}

func TestCreateAndChipInValidation(cur realm, t *testing.T) {
	setup()
	testing.SetHeight(100)
	testing.SetRealm(testing.NewUserRealm(creatorAddr))

	expectAbort(t, "target must be positive", func() {
		CreateJar(cross(cur), "Bad jar", 0, 200)
	})
	expectAbort(t, "deadline must be in the future", func() {
		CreateJar(cross(cur), "Bad jar", 100, 100) // height is 100
	})
	expectAbort(t, "name must not be empty", func() {
		CreateJar(cross(cur), "", 100, 200)
	})
	if JarCount(cross(cur)) != 0 {
		t.Fatalf("invalid CreateJar calls must not create jars")
	}

	id := CreateJar(cross(cur), "Good jar", 100, 200)

	// Chipping in without sending coins aborts.
	testing.SetRealm(testing.NewUserRealm(aliceAddr))
	testing.SetOriginSend(chain.Coins{})
	expectAbort(t, "chip in by sending ugnot", func() {
		ChipIn(cross(cur), id)
	})
	// Unknown jars abort.
	testing.SetOriginSend(chain.Coins{{Denom: "ugnot", Amount: 10}})
	expectAbort(t, "jar not found", func() {
		ChipIn(cross(cur), 999)
	})
	testing.SetRealm(testing.NewUserRealm(creatorAddr))
	expectAbort(t, "jar not found", func() {
		Release(cross(cur), 999)
	})
}

func TestRenderPages(cur realm, t *testing.T) {
	setup()
	testing.SetHeight(100)

	if got := Render(""); !strings.Contains(got, "No jars yet") {
		t.Fatalf("empty index should say there are no jars, got:\n%s", got)
	}

	testing.SetRealm(testing.NewUserRealm(creatorAddr))
	id := CreateJar(cross(cur), "Rainy day fund", 1000, 200)
	testing.SetRealm(testing.NewUserRealm(aliceAddr))
	testing.SetOriginSend(chain.Coins{{Denom: "ugnot", Amount: 250}})
	ChipIn(cross(cur), id)

	index := Render("")
	if !strings.Contains(index, "Rainy day fund") || !strings.Contains(index, "25%") {
		t.Fatalf("index should list the jar at 25%%, got:\n%s", index)
	}

	page := Render("1")
	for _, want := range []string{"Rainy day fund", "██████", "25%", "0.00025", "open", aliceAddr.String()} {
		if !strings.Contains(page, want) {
			t.Fatalf("jar page should contain %q, got:\n%s", want, page)
		}
	}

	if got := Render("42"); !strings.Contains(got, "does not exist") {
		t.Fatalf("unknown jar page should say so, got:\n%s", got)
	}
	if got := Render("nonsense"); !strings.Contains(got, "Unknown page") {
		t.Fatalf("bad path should be handled, got:\n%s", got)
	}
}
