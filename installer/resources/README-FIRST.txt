Mac Mini VPN Gateway

This installer places:

- The app in /Applications/Mac Mini VPN Gateway.app
- The gateway runtime in /Library/Application Support/Mac Mini VPN Gateway/runtime

Before starting the gateway on a new Mac, open:

/Library/Application Support/Mac Mini VPN Gateway/runtime/config.env

Review LAN_IF, LAN_IP, LAN_CIDR, TEST_IP, and MAX_MSS for that home network.

The app uses administrator authorization for gateway start, stop, launchd
install, and launchd uninstall actions.
