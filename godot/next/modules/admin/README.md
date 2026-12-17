# Ironclad Administration Module

The administration module is an optional server-side control surface for a
separate phone client. It exposes role-based command permissions and audit
events through `scripts/admin_service.gd`; a transport adapter will provide the
authenticated WebSocket/HTTPS connection without exposing MySQL or the ENet
gameplay port.

The initial roles are Owner, Administrator, Moderator and Support. Commands
must register a permission and execute only after an authenticated session is
validated. The phone client will consume server status, player moderation,
module management and announcement commands through this contract.

The current milestone defines the contract and storage migration. TLS,
administrator identity provisioning, rate limiting and the remote transport
are required before exposing it outside a private LAN.
