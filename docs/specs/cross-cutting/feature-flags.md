<!-- Copyright © 2026 Sangwook Han -->
<!-- SPDX-License-Identifier: Apache-2.0 -->

# Feature Flags

| Prefix | Owns |
| --- | --- |
| FLAG | Keeping a capability that is still in development out of release builds |

## Purpose

A capability is developed on the main line together with released work,
and takes more than one change to complete. A feature flag keeps it
available for development and testing while no release build shows any
part of it.

## Requirements

- **FLAG-001** — A capability that is still in development shall be
  behind one named feature flag. The specification of that capability
  names its flag and states what an off build keeps.
- **FLAG-002** — A feature flag is fixed by the build: on in development
  (debug) builds and off in every release build, with the same value on
  iOS and Android. A release build is off on every distribution path:
  tester distribution, store review, and public release. No user
  setting, remote configuration, or detection of the distribution
  channel shall change a flag.
- **FLAG-003** — While a flag is off, the capability behind it shall
  have no surface and shall take no action. Everything outside the
  capability shall behave as if the capability did not exist.
- **FLAG-004** — Being off shall not delete, rewrite, or convert data
  the capability stored while on. When the flag is on again over the
  same data, that data shall be available as it was.
- **FLAG-005** — Every part added to a capability later, on either
  platform, shall be behind the capability's flag from its first build.
- **FLAG-006** — A flag stays until its capability as a whole is
  approved for release. Removing the flag is that release decision; it
  is made for both platforms and recorded in the capability's
  specification.
- **FLAG-007** — A development build provides the part of a capability
  its platform has implemented. A platform that has not implemented the
  capability still carries the flag, so the rule for its release builds
  is already fixed.

## Current flags

| Flag | Capability | Specification |
| --- | --- | --- |
| Shooting record | Shooting sessions and session notes, and every later part of the shooting record | `timers/shooting-sessions.md` (SESSION-AVAIL) |
