# Fixtures

JSON samples shaped exactly like the h-dashboard API responses. Every file is
validated against the backend's OpenAPI contract by
`test/contract/contract_test.dart` (each file must be listed there with the
operation it stands for). All values are synthetic (no real national codes or
tokens; `/api/user` and `/api/me` carry masked codes as the server sends).
When a staging server is available, replace them with sanitised real
responses, keeping the same file names.
