package com.haruchip.domain.group.entity;

/** Flutter {@code GroupRole}: host / subHost / member */
public enum GroupRole {
    HOST, SUB_HOST, MEMBER;

    public boolean canManageRoom() {
        return this == HOST || this == SUB_HOST;
    }
}
