/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDMenuKeyCodes.h — the keys Team Arena's menus are given (ioq3's
 * client/keycodes.h, up to the AUX keys), named Q3_K_ where the engine says
 * K_: Doom 3's own (UDUI's idWindow.h) have other numbers. A character typed
 * is its code with Q3_K_CHAR_FLAG; the other keys are lowercased ASCII.
 */

#ifndef UDMenuKeyCodes_h
#define UDMenuKeyCodes_h

typedef enum {
	Q3_K_TAB = 9,
	Q3_K_ENTER = 13,
	Q3_K_ESCAPE = 27,
	Q3_K_SPACE = 32,

	Q3_K_BACKSPACE = 127,

	Q3_K_COMMAND = 128,
	Q3_K_CAPSLOCK,
	Q3_K_POWER,
	Q3_K_PAUSE,

	Q3_K_UPARROW,
	Q3_K_DOWNARROW,
	Q3_K_LEFTARROW,
	Q3_K_RIGHTARROW,

	Q3_K_ALT,
	Q3_K_CTRL,
	Q3_K_SHIFT,
	Q3_K_INS,
	Q3_K_DEL,
	Q3_K_PGDN,
	Q3_K_PGUP,
	Q3_K_HOME,
	Q3_K_END,

	Q3_K_F1,
	Q3_K_F2,
	Q3_K_F3,
	Q3_K_F4,
	Q3_K_F5,
	Q3_K_F6,
	Q3_K_F7,
	Q3_K_F8,
	Q3_K_F9,
	Q3_K_F10,
	Q3_K_F11,
	Q3_K_F12,
	Q3_K_F13,
	Q3_K_F14,
	Q3_K_F15,

	Q3_K_KP_HOME,
	Q3_K_KP_UPARROW,
	Q3_K_KP_PGUP,
	Q3_K_KP_LEFTARROW,
	Q3_K_KP_5,
	Q3_K_KP_RIGHTARROW,
	Q3_K_KP_END,
	Q3_K_KP_DOWNARROW,
	Q3_K_KP_PGDN,
	Q3_K_KP_ENTER,
	Q3_K_KP_INS,
	Q3_K_KP_DEL,
	Q3_K_KP_SLASH,
	Q3_K_KP_MINUS,
	Q3_K_KP_PLUS,
	Q3_K_KP_NUMLOCK,
	Q3_K_KP_STAR,
	Q3_K_KP_EQUALS,

	Q3_K_MOUSE1,
	Q3_K_MOUSE2,
	Q3_K_MOUSE3,
	Q3_K_MOUSE4,
	Q3_K_MOUSE5,

	Q3_K_MWHEELDOWN,
	Q3_K_MWHEELUP,

	Q3_K_JOY1,
	Q3_K_JOY2,
	Q3_K_JOY3,
	Q3_K_JOY4,
	Q3_K_JOY5,
	Q3_K_JOY6,
	Q3_K_JOY7,
	Q3_K_JOY8,
	Q3_K_JOY9,
	Q3_K_JOY10,
	Q3_K_JOY11,
	Q3_K_JOY12,
	Q3_K_JOY13,
	Q3_K_JOY14,
	Q3_K_JOY15,
	Q3_K_JOY16,
	Q3_K_JOY17,
	Q3_K_JOY18,
	Q3_K_JOY19,
	Q3_K_JOY20,
	Q3_K_JOY21,
	Q3_K_JOY22,
	Q3_K_JOY23,
	Q3_K_JOY24,
	Q3_K_JOY25,
	Q3_K_JOY26,
	Q3_K_JOY27,
	Q3_K_JOY28,
	Q3_K_JOY29,
	Q3_K_JOY30,
	Q3_K_JOY31,
	Q3_K_JOY32,

	Q3_K_AUX1,
	Q3_K_AUX2,
	Q3_K_AUX3,
	Q3_K_AUX4,
	Q3_K_AUX5,
	Q3_K_AUX6,
	Q3_K_AUX7,
	Q3_K_AUX8,
	Q3_K_AUX9,
	Q3_K_AUX10,
	Q3_K_AUX11,
	Q3_K_AUX12,
	Q3_K_AUX13,
	Q3_K_AUX14,
	Q3_K_AUX15,
	Q3_K_AUX16,
} UDMenuKeyCode;

/// The key events a character typed: its code, ORed with this.
#define Q3_K_CHAR_FLAG 1024

#endif
