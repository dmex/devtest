/*
 * Copyright (c) 2022 Winsider Seminars & Solutions, Inc.  All rights reserved.
 *
 * This file is part of System Informer.
 *
 * Authors:
 *
 *     wj32    2015
 *     dmex    2017-2022
 *
 */

#ifndef GPUMINI_H
#define GPUMINI_H

BOOLEAN EtpGpuListSectionCallback(
    _In_ struct _PH_MINIINFO_LIST_SECTION *ListSection,
    _In_ PH_MINIINFO_LIST_SECTION_MESSAGE Message,
    _In_ PVOID Parameter1,
    _In_opt_ PVOID Parameter2
    );

LONG NTAPI EtpGpuListSectionProcessCompareFunction(
    _In_ PCVOID elem1,
    _In_ PCVOID elem2,
    _In_opt_ PVOID Context
    );

LONG NTAPI EtpGpuListSectionNodeCompareFunction(
    _In_ PCVOID elem1,
    _In_ PCVOID elem2,
    _In_opt_ PVOID Context
    );

BOOLEAN EtpGpuMemoryListSectionCallback(
    _In_ struct _PH_MINIINFO_LIST_SECTION *ListSection,
    _In_ PH_MINIINFO_LIST_SECTION_MESSAGE Message,
    _In_ PVOID Parameter1,
    _In_opt_ PVOID Parameter2
    );

LONG NTAPI EtpGpuMemoryListSectionProcessCompareFunction(
    _In_ PCVOID elem1,
    _In_ PCVOID elem2,
    _In_opt_ PVOID Context
    );

LONG NTAPI EtpGpuMemoryListSectionNodeCompareFunction(
    _In_ PCVOID elem1,
    _In_ PCVOID elem2,
    _In_opt_ PVOID Context
    );

#endif
