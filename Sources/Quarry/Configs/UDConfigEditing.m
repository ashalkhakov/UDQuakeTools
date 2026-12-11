/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * UDConfigEditing.m
 */

#import "UDConfigEditing.h"
#import "UDBaseDocument.h"

@implementation UDConfigProblem (UDIssue)

- (NSDictionary *)issueIn:(NSData *)text {
    return @{ UDIssueLine: @([self lineIn:text]), UDIssueMessage: self.message, UDIssueError: @(self.isError) };
}

@end

@implementation UDStructuredTextEditorViewController (UDConfigEditing)

- (void)showProblems:(NSArray<UDConfigProblem *> *)problems source:(NSString *)source {
    NSData *text = self.currentTextData;
    NSMutableArray<NSDictionary *> *issues = [NSMutableArray arrayWithCapacity:problems.count];
    for (UDConfigProblem *problem in problems) {
        [issues addObject:[problem issueIn:text]];
    }
    [self setIssues:issues source:source];
}

- (NSUndoManager *)editUndoManager {
    return self.document.undoManager;
}

@end
