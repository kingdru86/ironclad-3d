extends RefCounted
## The shared wiring of the account server: one place that holds the services
## and the per-request state, so each service stays small and independent.
##
## Built by auth_http.gd (the composition root). Services read what they need
## through `ctx` and never construct each other.

const PermissionsType := preload("res://permissions.gd")
const AuditLogType := preload("res://audit_log.gd")
const ProfileRulesType := preload("res://profile_rules.gd")
const ModuleServiceType := preload("res://module_service.gd")
const RateLimiterType := preload("res://core/rate_limiter.gd")

## Infrastructure.
var permissions := PermissionsType.new()
var audit := AuditLogType.new()
var profile_rules := ProfileRulesType.new()
var rates := RateLimiterType.new()
var modules := ModuleServiceType.new()

## Services (assigned by the composition root).
var store
var passwords
var sessions
var profiles
var friends
var characters
var auth
var admin
var router
var realtime

## Per-request state.
## The address of the request being processed ("local" when called directly in tests).
var request_ip := "local"

## Settings read from the environment at start-up.
var register_limit_per_hour := 10
