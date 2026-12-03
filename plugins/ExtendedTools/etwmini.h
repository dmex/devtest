/*
 * Copyright (c) 2022 Winsider Seminars & Solutions, Inc.  All rights reserved.
 *
 * This file is part of System Informer.
 *
 * Authors:
 *
 *     wj32    2015
 *
 */

#ifndef ETWMINI_H
#define ETWMINI_H

BOOLEAN EtpDiskListSectionCallback(
    _In_ struct _PH_MINIINFO_LIST_SECTION *ListSection,
    _In_ PH_MINIINFO_LIST_SECTION_MESSAGE Message,
    _In_ PVOID Parameter1,
    _In_ PVOID Parameter2
    );

LONG NTAPI EtpDiskListSectionProcessCompareFunction(
    _In_ PCVOID elem1,
    _In_ PCVOID elem2,
    _In_opt_ PVOID Context
    );

LONG NTAPI EtpDiskListSectionNodeCompareFunction(
    _In_ PCVOID elem1,
    _In_ PCVOID elem2,
    _In_opt_ PVOID Context
    );

BOOLEAN EtpNetworkListSectionCallback(
    _In_ struct _PH_MINIINFO_LIST_SECTION *ListSection,
    _In_ PH_MINIINFO_LIST_SECTION_MESSAGE Message,
    _In_ PVOID Parameter1,
    _In_ PVOID Parameter2
    );

LONG NTAPI EtpNetworkListSectionProcessCompareFunction(
    _In_ PCVOID elem1,
    _In_ PCVOID elem2,
    _In_opt_ PVOID Context
    );

LONG NTAPI EtpNetworkListSectionNodeCompareFunction(
    _In_ PCVOID elem1,
    _In_ PCVOID elem2,
    _In_opt_ PVOID Context
    );

#endif
