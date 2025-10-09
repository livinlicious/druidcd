# DCD (Druid Cooldown Check)

A lightweight addon that automatically tracks and displays druid battle resurrection and tranquility cooldowns in raid environments using BigWigs Spell Requests.

## Features

- Automatic background cooldown tracking (checks every 60 seconds)
- Tracks both Rebirth (battle resurrection) and Tranquility cooldowns
- Integrates with BigWigs Spell Requests addon
- Persistent storage - remembers cooldowns across sessions
- Clean, concise cooldown display
- Raid chat announcements
- Test mode for debugging (10-second intervals)

## Requirements

- **BigWigs** addon with **Spell Requests** module enabled
- Other raid druids must also have BigWigs with Spell Requests enabled

## Installation

1. Copy the `dcd` folder to your WoW AddOns directory
2. Reload your UI or restart WoW
3. Ensure BigWigs Spell Requests is enabled in BigWigs options

## Usage

### Commands

```
/dcd - Display cooldowns in chat
/dcd raid - Announce cooldowns to raid chat
/dcd testmode - Toggle test mode (10s intervals + debug output)
```

### Output Format

The addon displays cooldowns in a concise format:

```
BREZ - Ready: Livn, Druid1 --- CD: Druid2:24m, Druid3:12m
TRANQ - Ready: Druid1 --- CD: Livn:8m, Druid2:5m
```

- **Ready** - Druids with spell available
- **CD** - Druids with spell on cooldown (shows minutes remaining, rounded up)

## How It Works

1. Automatically sends cooldown requests every 60 seconds (alternates between checking Rebirth and Tranquility)
2. Captures responses from BigWigs Spell Requests
3. Stores cooldown data locally with timestamps
4. Calculates remaining cooldowns based on stored cast times
5. Displays current status for all druids in your raid

## Test Mode

Enable test mode for development or troubleshooting:
- Reduces sync interval to 10 seconds
- Displays debug output in chat
- Shows captured BigWigs messages
- Persists across sessions

## Technical Details

**Tracked Spells:**
- Rebirth (30-minute cooldown)
- Tranquility (10-minute cooldown)

**Data Storage:**
- Uses SavedVariables (DCD_DB) for persistent storage
- Stores cast timestamps, not remaining durations
- Automatically updates calculations in real-time

**BigWigs Integration:**
- Hooks into BigWigsSpellRequests.Message
- Captures cooldown responses during sync
- Suppresses output during background syncs to avoid chat spam

## Disclaimer

**USE AT YOUR OWN RISK**

- This addon is provided **AS-IS** with no warranty
- I do not provide support for this addon
- If you encounter issues, you can fork the code and modify it yourself
- Consider using AI tools (like Claude 4.5) to create your own version
- I maintain this addon only as long as I personally use it
- No guarantee of future compatibility or updates
- No responses to feature requests or support inquiries

## License

Feel free to modify, fork, or redistribute as needed.

## Credits

Built for Vanilla/TBC WoW. Integrates with BigWigs by Funkydude and team.
