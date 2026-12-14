// PKGPATH: gno.land/r/demo/goaljar/main

package main

import (
	"chain"
	"chain/banker"
	"testing"

	"gno.land/r/demo/goaljar"
)

// End-to-end GoalJar flow, mirroring how the disperse example
// filetest simulates coin envelopes: this main realm is the money
// source, and every ChipIn is preceded by moving the same amount
// into the goaljar realm (what a real maketx call envelope does)
// plus testing.SetOriginSend. All testing.Set* calls are inline:
// they only take effect in the calling function's own frame.
func main(cur realm) {
	mainAddr := chain.PackageAddress("gno.land/r/demo/goaljar/main")
	jarAddr := chain.PackageAddress("gno.land/r/demo/goaljar")
	creator := address("g1wdjkuer9wgc47h6lta047h6lta047h6l56jtjc")
	alice := address("g1wfjkx6tsd9jkuap3ta047h6lta047h6lkk20gv")
	bob := address("g1dmt3sa5ucvecxuhf3j6ne5r0e3z4x7h6c03xc0")

	b := banker.NewBanker(banker.BankerTypeRealmSend, cur)
	testing.IssueCoins(mainAddr, chain.Coins{{Denom: "ugnot", Amount: 1000000}})
	testing.SetHeight(100)

	// Jar 1: a funded jar, released to its creator.
	testing.SetRealm(testing.NewUserRealm(creator))
	id1 := goaljar.CreateJar(cross(cur), "Rainy day fund", 1000, 200)
	println("created jar:", id1)

	// Alice chips in 600.
	b.SendCoins(mainAddr, jarAddr, chain.Coins{{Denom: "ugnot", Amount: 600}})
	testing.SetRealm(testing.NewUserRealm(alice))
	testing.SetOriginSend(chain.Coins{{Denom: "ugnot", Amount: 600}})
	goaljar.ChipIn(cross(cur), id1)

	// Bob chips in 500, overshooting the 1000 target (1100 total).
	b.SendCoins(mainAddr, jarAddr, chain.Coins{{Denom: "ugnot", Amount: 500}})
	testing.SetRealm(testing.NewUserRealm(bob))
	testing.SetOriginSend(chain.Coins{{Denom: "ugnot", Amount: 500}})
	goaljar.ChipIn(cross(cur), id1)
	println("jar balance after chip-ins:", b.GetCoin(jarAddr, "ugnot"))

	// The creator releases the whole pot.
	testing.SetRealm(testing.NewUserRealm(creator))
	pot := goaljar.Release(cross(cur), id1)
	println("released pot:", pot)
	println("creator balance:", b.GetCoin(creator, "ugnot"))
	println("jar balance after release:", b.GetCoin(jarAddr, "ugnot"))

	// Jar 2: a missed jar, refunded after its deadline.
	testing.SetRealm(testing.NewUserRealm(creator))
	id2 := goaljar.CreateJar(cross(cur), "New bike", 5000, 150)
	println("created jar:", id2)

	// Bob chips in 100.
	b.SendCoins(mainAddr, jarAddr, chain.Coins{{Denom: "ugnot", Amount: 100}})
	testing.SetRealm(testing.NewUserRealm(bob))
	testing.SetOriginSend(chain.Coins{{Denom: "ugnot", Amount: 100}})
	goaljar.ChipIn(cross(cur), id2)
	println("jar balance after chip-in:", b.GetCoin(jarAddr, "ugnot"))

	// Deadline reached with the goal missed (100 < 5000): bob refunds.
	testing.SetHeight(150)
	testing.SetRealm(testing.NewUserRealm(bob))
	back := goaljar.Refund(cross(cur), id2)
	println("refunded to bob:", back)
	println("bob balance:", b.GetCoin(bob, "ugnot"))
	println("jar balance after refund:", b.GetCoin(jarAddr, "ugnot"))

	println("total jars:", goaljar.JarCount(cross(cur)))
}

// Output:
// created jar: 1
// jar balance after chip-ins: 1100
// released pot: 1100
// creator balance: 1100
// jar balance after release: 0
// created jar: 2
// jar balance after chip-in: 100
// refunded to bob: 100
// bob balance: 100
// jar balance after refund: 0
// total jars: 2
