public class CustomApprovalTriggerHandler {

    public static void afterUpdate(
        List<Approval_Custom__c> newRecords,
        Map<Id, Approval_Custom__c> oldMap
    ) {
        System.debug(LoggingLevel.ERROR,
            'CustomApprovalTriggerHandler: Started');

        Set<Id> updatedApprovalIds = new Set<Id>();
        Set<Id> orderProductIds = new Set<Id>();

        for (Approval_Custom__c approval : newRecords) {

            Approval_Custom__c oldApproval =
                oldMap.get(approval.Id);

            if (
                (approval.Status__c == 'Approved' ||
                 approval.Status__c == 'Rejected') &&
                oldApproval.Status__c != approval.Status__c
            ) {
                updatedApprovalIds.add(approval.Id);

                if (approval.Order_Product__c != null) {
                    orderProductIds.add(approval.Order_Product__c);
                }
            }
        }

        // Identify the latest-created Approval Custom
        // for each Order Product.
        if (!orderProductIds.isEmpty()) {

            List<Approval_Custom__c> approvalRecords = [
                SELECT Id,
                       Order_Product__c,
                       CreatedDate,
                       Eligible_for_resync__c
                FROM Approval_Custom__c
                WHERE Order_Product__c IN :orderProductIds
                ORDER BY CreatedDate DESC, Id DESC
            ];

            Map<Id, Id> latestApprovalByOrderProduct =
                new Map<Id, Id>();

            List<Approval_Custom__c> recordsToUpdate =
                new List<Approval_Custom__c>();

            for (Approval_Custom__c approval : approvalRecords) {

                Id orderProductId = approval.Order_Product__c;

                Boolean isLatest = false;

                if (!latestApprovalByOrderProduct.containsKey(orderProductId)) {

                    latestApprovalByOrderProduct.put(
                        orderProductId, approval.Id
                    );

                    isLatest = true;
                }

                if (approval.Eligible_for_resync__c != isLatest) {

                    recordsToUpdate.add(
                        new Approval_Custom__c(
                            Id = approval.Id,
                            Eligible_for_resync__c = isLatest
                        )
                    );
                }
            }

            if (!recordsToUpdate.isEmpty()) {
                update recordsToUpdate;
            }
        }

        // Existing sync-back functionality
        if (!updatedApprovalIds.isEmpty()) {

            System.enqueueJob(
                new CustomApprovalSyncBackQueueable(
                    updatedApprovalIds
                )
            );
        }

        System.debug(LoggingLevel.ERROR,
            'CustomApprovalTriggerHandler: Completed');
    }
}