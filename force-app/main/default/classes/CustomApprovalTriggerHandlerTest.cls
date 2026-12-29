@IsTest
private class CustomApprovalTriggerHandlerTest {
    @TestSetup
    static void setupData() {

        Id pricebookId = Test.getStandardPricebookId();

        Excelitas_Site__c site = new Excelitas_Site__c(
            Name = 'Approval Test Site',
            Legal_Company_Name__c = 'Excelitas Technologies Singapore, Pte. Ltd.',
            Site_Address_Line_1__c = '8 Tractor Road',
            Site_City__c = 'Singapore',
            Site_Country__c = 'Singapore',
            Site_Zip_Postal_Code__c = '627969'
        );
        insert site;

        List<Product2> products =
            TestDataFactory.buildProductStructure(4, site);

        Account acc =
            TestDataFactory.createAccount('Test Account');

        Order ord = new Order(
            Pricebook2Id = pricebookId,
            AccountId = acc.Id,
            EffectiveDate = Date.today(),
            Status = 'Draft',
            Excelitas_Site__c = site.Id,
            PoDate = Date.today(),
            PoNumber = '99999999'
        );
        insert ord;

        List<PricebookEntry> entries = [
            SELECT Id, Product2Id
            FROM PricebookEntry
            WHERE Product2Id IN :products
            AND Pricebook2Id = :pricebookId
            AND CurrencyIsoCode = 'USD'
        ];

        System.assert(
            entries.size() >= 2,
            'At least two Pricebook Entries are required.'
        );

        List<OrderItem> items = new List<OrderItem>();

        for (Integer i = 0; i < 2; i++) {

            items.add(new OrderItem(
                OrderId = ord.Id,
                PricebookEntryId = entries[i].Id,
                UnitPrice = 10,
                Quantity = 1,
                Requested_Price_Change__c = 100,
                Warranty__c = false,
                Customer_Requested_Date__c = Date.today(),
                ServiceDate = Date.today(),
                Service__c = 'Ground'
            ));
        }

        insert items;

        TestDataFactory.setupApprovalRulesWithConditions();
    }
    // HELPER METHODS
    private static Id getOrderProduct(Integer indexValue) {

        List<OrderItem> items = [
            SELECT Id
            FROM OrderItem
            ORDER BY CreatedDate ASC, Id ASC
        ];

        System.assert(
            items.size() > indexValue,
            'Required OrderItem is missing.'
        );

        return items[indexValue].Id;
    }


    private static Approval_Custom__c createApproval(
        Id orderProductId,
        String status
    ) {

        Approval_Custom__c approval = new Approval_Custom__c(
            Status__c = status,
            Assigned_To__c = UserInfo.getUserId(),
            Order_Product__c = orderProductId,
            Eligible_for_resync__c = false,
            Auto_Approved__c = true
        );

        insert approval;

        return approval;
    }
    // 1. APPROVED STATUS
    @IsTest
    static void testApprovedStatus() {

        Approval_Custom__c approval =
            createApproval(null, 'Requested');

        Test.startTest();

        approval.Status__c = 'Approved';
        approval.Auto_Approved__c = true;

        update approval;

        Test.stopTest();

        Approval_Custom__c result = [
            SELECT Status__c, Eligible_for_resync__c
            FROM Approval_Custom__c
            WHERE Id = :approval.Id
        ];

        System.assertEquals('Approved', result.Status__c);
        System.assertEquals(false, result.Eligible_for_resync__c);
    }
    // 2. REJECTED STATUS
    @IsTest
    static void testRejectedStatus() {

        Approval_Custom__c approval =
            createApproval(null, 'Requested');

        Test.startTest();

        approval.Status__c = 'Rejected';
        approval.Auto_Approved__c = true;

        update approval;

        Test.stopTest();

        Approval_Custom__c result = [
            SELECT Status__c
            FROM Approval_Custom__c
            WHERE Id = :approval.Id
        ];

        System.assertEquals('Rejected', result.Status__c);
    }
    // 3. STATUS NOT CHANGED
    @IsTest
    static void testNoStatusChange() {

        Approval_Custom__c approval =
            createApproval(null, 'Requested');

        Test.startTest();

        approval.Auto_Approved__c = false;

        update approval;

        Test.stopTest();

        Approval_Custom__c result = [
            SELECT Status__c
            FROM Approval_Custom__c
            WHERE Id = :approval.Id
        ];

        System.assertEquals('Requested', result.Status__c);
    }
    // 4. LATEST APPROVAL CUSTOM ELIGIBILITY
    @IsTest
    static void testLatestApprovalEligibleForResync() {

        Id orderProductId = getOrderProduct(0);

        // Create two Approval Custom records
        Approval_Custom__c approval1 =
            createApproval(orderProductId, 'Requested');

        Approval_Custom__c approval2 =
            createApproval(orderProductId, 'Requested');

        // Get latest and older records
        List<Approval_Custom__c> orderedRecords = [
            SELECT Id, CreatedDate, Eligible_for_resync__c
            FROM Approval_Custom__c
            WHERE Order_Product__c = :orderProductId
            ORDER BY CreatedDate DESC, Id DESC
        ];

        Approval_Custom__c latestApproval = orderedRecords[0];
        Approval_Custom__c olderApproval = orderedRecords[1];

        // Make older record eligible initially
        olderApproval.Eligible_for_resync__c = true;
        update olderApproval;

        Test.startTest();

        latestApproval.Status__c = 'Approved';
        latestApproval.Auto_Approved__c = true;

        update latestApproval;

        Test.stopTest();

        Map<Id, Approval_Custom__c> results =
            new Map<Id, Approval_Custom__c>([
                SELECT Id, Status__c, Eligible_for_resync__c
                FROM Approval_Custom__c
                WHERE Id IN :new Set<Id>{
                    approval1.Id,
                    approval2.Id
                }
            ]);

        System.assertEquals(
            true,
            results.get(latestApproval.Id).Eligible_for_resync__c,
            'Latest Approval Custom should be eligible.'
        );

        System.assertEquals(
            false,
            results.get(olderApproval.Id).Eligible_for_resync__c,
            'Older Approval Custom should not be eligible.'
        );

        System.assertEquals(
            'Approved',
            results.get(latestApproval.Id).Status__c
        );
    }
    // 5. BULK UPDATE
    @IsTest
    static void testBulkUpdate() {

        List<Approval_Custom__c> approvals =
            new List<Approval_Custom__c>();

        for (Integer i = 0; i < 10; i++) {

            approvals.add(new Approval_Custom__c(
                Status__c = 'Requested',
                Assigned_To__c = UserInfo.getUserId(),
                Auto_Approved__c = true,
                Eligible_for_resync__c = false
            ));
        }

        insert approvals;

        for (Approval_Custom__c approval : approvals) {
            approval.Status__c = 'Approved';
        }

        Test.startTest();

        update approvals;

        Test.stopTest();

        for (Approval_Custom__c result : [
            SELECT Status__c
            FROM Approval_Custom__c
            WHERE Id IN :approvals
        ]) {
            System.assertEquals('Approved', result.Status__c);
        }
    }
    // 6. APPROVAL WITHOUT ORDER PRODUCT
    @IsTest
    static void testApprovalWithoutOrderProduct() {

        Approval_Custom__c approval =
            createApproval(null, 'Requested');

        Test.startTest();

        approval.Status__c = 'Approved';

        update approval;

        Test.stopTest();

        Approval_Custom__c result = [
            SELECT Status__c, Order_Product__c,
                   Eligible_for_resync__c
            FROM Approval_Custom__c
            WHERE Id = :approval.Id
        ];

        System.assertEquals('Approved', result.Status__c);
        System.assertEquals(null, result.Order_Product__c);
        System.assertEquals(false, result.Eligible_for_resync__c);
    }
    // 7. OLDER APPROVAL UPDATED
    @IsTest
    static void testOlderApprovalUpdated() {

        Id orderProductId = getOrderProduct(0);

        Approval_Custom__c firstApproval =
            createApproval(orderProductId, 'Requested');

        Approval_Custom__c latestApproval =
            createApproval(orderProductId, 'Requested');

        List<Approval_Custom__c> orderedRecords = [
            SELECT Id
            FROM Approval_Custom__c
            WHERE Order_Product__c = :orderProductId
            ORDER BY CreatedDate DESC, Id DESC
        ];

        Approval_Custom__c olderApproval = orderedRecords[1];

        Test.startTest();

        olderApproval.Status__c = 'Rejected';

        update olderApproval;

        Test.stopTest();

        Map<Id, Approval_Custom__c> results =
            new Map<Id, Approval_Custom__c>([
                SELECT Id, Eligible_for_resync__c
                FROM Approval_Custom__c
                WHERE Id IN :new Set<Id>{
                    firstApproval.Id,
                    latestApproval.Id
                }
            ]);

        System.assertEquals(
            false,
            results.get(olderApproval.Id).Eligible_for_resync__c
        );

        System.assertEquals(
            true,
            results.get(orderedRecords[0].Id).Eligible_for_resync__c
        );
    }

    // 8. ELIGIBILITY ALREADY CORRECT
    @IsTest
    static void testEligibilityAlreadyCorrect() {

        Id orderProductId = getOrderProduct(0);

        Approval_Custom__c olderApproval =
            createApproval(orderProductId, 'Requested');

        Approval_Custom__c latestApproval =
            createApproval(orderProductId, 'Requested');

        List<Approval_Custom__c> orderedRecords = [
            SELECT Id
            FROM Approval_Custom__c
            WHERE Order_Product__c = :orderProductId
            ORDER BY CreatedDate DESC, Id DESC
        ];

        Id latestId = orderedRecords[0].Id;
        Id olderId = orderedRecords[1].Id;

        // Set the eligibility flags correctly before approval
        update new List<Approval_Custom__c>{
            new Approval_Custom__c(
                Id = latestId,
                Eligible_for_resync__c = true
            )
        };

        Test.startTest();

        update new Approval_Custom__c(
            Id = latestId,
            Status__c = 'Approved'
        );

        Test.stopTest();

        Map<Id, Approval_Custom__c> results =
            new Map<Id, Approval_Custom__c>([
                SELECT Id, Eligible_for_resync__c
                FROM Approval_Custom__c
                WHERE Id IN :new Set<Id>{
                    olderApproval.Id,
                    latestApproval.Id
                }
            ]);

        System.assertEquals(
            true,
            results.get(latestId).Eligible_for_resync__c
        );

        System.assertEquals(
            false,
            results.get(olderId).Eligible_for_resync__c
        );
    }
}